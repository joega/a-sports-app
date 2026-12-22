#pragma once
#include <QQuickItem>
#include <QQuickWindow>
#include <QtQuickTest/quicktest.h>
#include <QtTest>

namespace QuickItems {
// A hidden dock and the active player can have controls with the same name.
// Search the visible visual tree, including delegates created by loaders.
inline QQuickItem *visible(QQuickItem *parent, const QString &name) {
    if (!parent->isVisible())
        return nullptr;
    if (parent->objectName() == name)
        return parent;
    for (auto *child : parent->childItems())
        if (auto *match = visible(child, name))
            return match;
    return nullptr;
}

inline void clickCenter(QQuickWindow *window, const QString &name) {
    QCoreApplication::processEvents();
    // Newly visible controls can exist before their layout assigns their final positions.
    QVERIFY2(QQuickTest::qWaitForPolish(window), qPrintable(name));
    auto *key = visible(window->contentItem(), name);
    QVERIFY2(key && key->isEnabled(), qPrintable(name));
    const auto center = key->mapToScene(key->boundingRect().center()).toPoint();
    QVERIFY2(QRect(QPoint(), window->size()).contains(center), qPrintable(name));
    QTest::mouseClick(window, Qt::LeftButton, Qt::NoModifier, center);
    QCoreApplication::processEvents();
}
} // namespace QuickItems
