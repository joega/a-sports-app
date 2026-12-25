// Compare matching SPORTS_TEST_CAPTURES trees, including per-scale subdirectories.
// Use the same Qt build, fonts, fixture cases and scale on both sides.
//   screenshot_diff docs/phase41/before docs/phase41/regular build/41/diff
#include <QCommandLineParser>
#include <QCoreApplication>
#include <QDirIterator>
#include <QImage>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QTextStream>
#include <QUrl>

static QStringList captures(const QDir &root)
{
    QStringList names;
    QDirIterator it(root.absolutePath(), {"*.png"}, QDir::Files, QDirIterator::Subdirectories);
    while (it.hasNext())
        names << root.relativeFilePath(it.next());
    return names;
}

static QString preview(const QDir &output, const QString &path, const QString &label)
{
    if (!QFile::exists(path))
        return "<div>Missing</div>";
    const auto relative = output.relativeFilePath(path);
    const auto url = QDir::isAbsolutePath(relative)
        ? QUrl::fromLocalFile(relative).toString(QUrl::FullyEncoded)
        : QString::fromLatin1(QUrl::toPercentEncoding(relative, "/"));
    return QString("<a href=\"%1\">%2<img loading=lazy src=\"%1\" alt=\"%2\"></a>")
        .arg(url.toHtmlEscaped(), label);
}

// Compare decoded RGBA values, ignoring PNG metadata and compression.
static QJsonObject compare(const QImage &before, QImage candidate, const QString &mask)
{
    QRect bounds;
    qint64 changed = 0;
    for (int y = 0; y < before.height(); ++y) {
        const auto *old = reinterpret_cast<const QRgb *>(before.constScanLine(y));
        auto *row = reinterpret_cast<QRgb *>(candidate.scanLine(y));
        for (int x = 0; x < before.width(); ++x) {
            if (old[x] != row[x]) {
                ++changed;
                bounds |= QRect(x, y, 1, 1);
                row[x] = qRgb(255, 45, 125);
            } else {
                const int shade = qGray(row[x]) / 2;
                row[x] = qRgb(shade, shade, shade);
            }
        }
    }
    if (!changed)
        return {{"status", "identical"}};
    if (!candidate.save(mask))
        return {{"status", "mask write failed"}};
    return {{"status", "changed"}, {"pixels", changed}, {"mask", QFileInfo(mask).fileName()},
            {"bounds", QJsonArray{bounds.x(), bounds.y(), bounds.width(), bounds.height()}}};
}

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    QCommandLineParser parser;
    parser.setApplicationDescription("Compare PNG captures by relative path. Open OUTPUT/index.html locally. "
        "Returns 2 for missing, invalid or resized pairs and report errors.");
    parser.addHelpOption();
    parser.addOption({"strict", "Also return 1 for pixel changes."});
    parser.addPositionalArgument("BEFORE", "Baseline capture directory.");
    parser.addPositionalArgument("CANDIDATE", "New capture directory.");
    parser.addPositionalArgument("OUTPUT", "New report directory outside both capture trees.");
    parser.process(app);
    const auto args = parser.positionalArguments();
    if (args.size() != 3)
        parser.showHelp(2);
    const QDir before(args[0]), candidate(args[1]), output(args[2]);
    if (!before.exists() || !candidate.exists() || !output.mkpath(".") || !output.isEmpty()) {
        qCritical("Provide two existing input directories and a new or empty output directory.");
        return 2;
    }
    for (const auto &root : {before, candidate}) {
        const auto relative = QDir(root.canonicalPath()).relativeFilePath(output.canonicalPath());
        if (!relative.startsWith("../") && !QDir::isAbsolutePath(relative)) {
            qCritical("Keep the report outside the capture trees.");
            return 2;
        }
    }
    QStringList names = captures(before) + captures(candidate);
    names.removeDuplicates();
    names.sort();
    if (names.isEmpty()) {
        qCritical("No PNG captures found.");
        return 2;
    }
    QJsonArray results;
    QString rows;
    int changed = 0, errors = 0;
    for (const auto &name : names) {
        const auto left = before.absoluteFilePath(name), right = candidate.absoluteFilePath(name);
        const auto a = QImage(left, "PNG").convertToFormat(QImage::Format_ARGB32);
        const auto b = QImage(right, "PNG").convertToFormat(QImage::Format_ARGB32);
        const auto mask = output.absoluteFilePath(QString("diff-%1.png").arg(results.size()));
        QJsonObject entry;
        if (!QFile::exists(left))
            entry["status"] = "added";
        else if (!QFile::exists(right))
            entry["status"] = "missing";
        else if (a.isNull() || b.isNull())
            entry["status"] = "unreadable";
        else if (a.size() != b.size())
            entry["status"] = "resized";
        else
            entry = compare(a, b, mask);
        entry["file"] = name;
        entry["before"] = QJsonArray{a.width(), a.height()};
        entry["candidate"] = QJsonArray{b.width(), b.height()};
        results.append(entry);
        auto status = entry["status"].toString();
        if (status == "identical")
            continue;
        if (status == "changed") {
            ++changed;
            status += QString(" · %1 pixels").arg(entry["pixels"].toInteger());
        } else {
            ++errors;
        }
        rows += QString("<h2>%1 · %2</h2><section>").arg(name.toHtmlEscaped(), status);
        rows += preview(output, left, QString("Before %1 × %2").arg(a.width()).arg(a.height()));
        rows += preview(output, right, QString("Candidate %1 × %2").arg(b.width()).arg(b.height()));
        if (entry.contains("mask"))
            rows += preview(output, mask, "Changed pixels");
        rows += "</section>\n";
    }
    const auto summary = QString("%1 captures · %2 changed · %3 unmatched or invalid · %4 identical")
        .arg(results.size()).arg(changed).arg(errors).arg(results.size() - changed - errors);
    const auto html = QStringLiteral(
        "<!doctype html><meta charset=utf-8><title>Screenshot comparison</title>"
        "<style>body{font:16px system-ui;margin:2%;background:#101923;color:white}"
        "section{display:grid;grid-template-columns:repeat(3,1fr);gap:1em}"
        "a{color:#89dfef}img{display:block;width:100%;margin-top:.5em}h2{font-size:1em;margin-top:2em}</style>"
        "<h1>Screenshot comparison</h1>") + summary +
        "<p>Pink marks every changed pixel. Open images at full size to check edges, spacing and contrast. "
        "<a href=\"report.json\">All results with bounds [x, y, width, height]</a></p>" + rows;
    const auto save = [&output](const QString &name, const QByteArray &data) {
        QFile file(output.filePath(name));
        return file.open(QIODevice::WriteOnly) && file.write(data) == data.size() && file.flush();
    };
    if (!save("report.json", QJsonDocument(results).toJson()) || !save("index.html", html.toUtf8())) {
        qCritical("Cannot write comparison report.");
        return 2;
    }
    QTextStream(stdout) << summary << "\n" << output.absoluteFilePath("index.html") << "\n";
    if (errors)
        return 2;
    return changed && parser.isSet("strict") ? 1 : 0;
}
