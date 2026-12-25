// Native build tool. Use the same image plugins as the app, without a display.
#include <QBuffer>
#include <QCoreApplication>
#include <QFile>
#include <QImage>
#include <QImageWriter>
#include <QSaveFile>
#include <cstdio>

int main(int argc, char **argv) {
    QCoreApplication app(argc, argv);
    const auto args = app.arguments();
    if (args.size() != 4)
        return 2;
    const bool logo = args[1] == "logo";
    const auto format = logo ? QByteArray("webp") : args[1].toLatin1();
    const auto error = [&](const QString &reason) {
        std::fprintf(stderr, "Packing %s: %s\n", qPrintable(args[2]), qPrintable(reason));
        return 1;
    };

    QFile input(args[2]);
    if (!input.open(QIODevice::ReadOnly))
        return error(input.errorString());
    const auto original = input.readAll();
    const auto image = QImage::fromData(original);
    if (image.isNull())
        return error("Invalid artwork master");
    if (args[1] == "station") {
        const auto preview = image.width() > 256 ? image.scaledToWidth(256, Qt::SmoothTransformation) : image;
        QSaveFile output(args[3]);
        if (!output.open(QIODevice::WriteOnly) || !preview.save(&output, "png") || !output.commit())
            return error(output.errorString());
        return 0;
    }

    QBuffer buffer;
    buffer.open(QIODevice::WriteOnly);
    QImageWriter writer(&buffer, format);
    writer.setQuality(logo ? 100 : 94);
    writer.setOptimizedWrite(true);
    if (!writer.write(image))
        return error(writer.errorString());

    const auto decoded = QImage::fromData(buffer.data());
    if (decoded.size() != image.size())
        return error("Invalid encoded dimensions");
    // Lossless WebP may discard hidden RGB under completely transparent pixels.
    // Preserve everything visible, including semitransparent edges.
    const bool unchanged = !logo || decoded.convertToFormat(QImage::Format_ARGB32_Premultiplied)
                                     == image.convertToFormat(QImage::Format_ARGB32_Premultiplied);
    const auto &bytes = unchanged && buffer.size() < original.size() ? buffer.data() : original;
    QSaveFile output(args[3]);
    if (!output.open(QIODevice::WriteOnly) || output.write(bytes) != bytes.size() || !output.commit())
        return error(output.errorString());
    return 0;
}
