#pragma once

#include <QObject>
#include <QVariantMap>

class WindowHelper : public QObject {
    Q_OBJECT
public:
    explicit WindowHelper(QObject *parent = nullptr);

    Q_INVOKABLE void activateOverlay(QObject *qmlWindow);
    Q_INVOKABLE void showPassiveOsd(QObject *qmlWindow);
    Q_INVOKABLE void raiseInteractiveNoFocus(QObject *qmlWindow);
    Q_INVOKABLE QVariantMap activeScreenGeometry() const;
    Q_INVOKABLE QVariantMap primaryScreenGeometry() const;
};
