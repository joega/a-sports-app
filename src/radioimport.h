#pragma once
#include <QByteArray>
#include <QStringList>
#include <QVariantMap>

namespace RadioImport {
// Desktop preferences are self-contained. Convert the widget's shell object
// and optional custom station array independently. Keep stations private.
QVariantMap convert(const QByteArray &data, bool widget, QStringList &warnings, QString &error);
QByteArray widgetBackup(const QByteArray &shell);
}
