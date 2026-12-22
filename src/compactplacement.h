#pragma once

#include <QObject>
#include <QProcess>
#include <QSize>
#include <QTimer>

// Optional Hyprland integration. Only the live main window has a controller.
class CompactPlacement final : public QObject {
    Q_OBJECT
  public:
    static CompactPlacement *create(QObject *parent);
    ~CompactPlacement() override;
    Q_INVOKABLE void place(bool compact, QSize size);
    Q_INVOKABLE void resized();
    Q_INVOKABLE bool canRemember() const { return confirmedFloat; }

  private:
    explicit CompactPlacement(const QString &program, QObject *parent);
    void inspect();
    void finished(int code);

    QProcess process;
    QTimer retry, timeout;
    QSize requested;
    bool compact = false;
    enum class FullLayout { Unknown, Floating, Tiled };
    FullLayout fullLayout = FullLayout::Unknown;
    bool confirmedFloat = false;
    bool positioning = false;
    bool dispatching = false;
    int attempts = 0;
};
