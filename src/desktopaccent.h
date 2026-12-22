#pragma once

#include <QColor>
#include <QFileSystemWatcher>
#include <QTimer>

class Profile;

// Optional accent for the dark glass controls. No shell or IPC dependency.
class DesktopAccent final : public QObject {
    Q_OBJECT
    Q_PROPERTY(QColor color READ color NOTIFY changed)
    Q_PROPERTY(bool available READ available NOTIFY changed)
  public:
    DesktopAccent(Profile &profile, QString current, QObject *parent = nullptr);
    QColor color() const { return available() ? accent : QColor("#7df4d2"); }
    bool available() const { return accent.isValid(); }

  signals:
    void changed();

  private:
    void reload();
    const QString directory;
    QFileSystemWatcher watcher;
    QTimer debounce;
    QColor accent;
    bool enabled = false;
};
