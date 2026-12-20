#pragma once
#include <QByteArray>
#include <QStringList>
#include <QVariantMap>

namespace SportImport {
// Converts an in-memory snapshot only. No session state or alert history is copied.
QVariantMap convert(const QByteArray &data, bool widget, QStringList &warnings, QString &error);
} // namespace SportImport
