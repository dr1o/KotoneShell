#pragma once

#include <QAbstractNativeEventFilter>
#include <QObject>
#include <QWindow>

class FramelessWindowHelper : public QObject, public QAbstractNativeEventFilter {
    Q_OBJECT
    Q_PROPERTY(int titleBarHeight READ titleBarHeight WRITE setTitleBarHeight NOTIFY titleBarHeightChanged)
    Q_PROPERTY(int rightExcludeWidth READ rightExcludeWidth WRITE setRightExcludeWidth NOTIFY rightExcludeWidthChanged)
    Q_PROPERTY(int leftExcludeWidth READ leftExcludeWidth WRITE setLeftExcludeWidth NOTIFY leftExcludeWidthChanged)
    Q_PROPERTY(bool isMaximized READ isMaximized NOTIFY isMaximizedChanged)

public:
    explicit FramelessWindowHelper(QObject *parent = nullptr);
    ~FramelessWindowHelper() override;

    int titleBarHeight() const { return m_titleBarHeight; }
    void setTitleBarHeight(int h);

    int rightExcludeWidth() const { return m_rightExcludeWidth; }
    void setRightExcludeWidth(int w);

    int leftExcludeWidth() const { return m_leftExcludeWidth; }
    void setLeftExcludeWidth(int w);

    bool isMaximized() const { return m_isMaximized; }

    Q_INVOKABLE void attachWindow(QObject *qmlWindow);
    Q_INVOKABLE void minimizeWindow();
    Q_INVOKABLE void toggleMaximize();
    Q_INVOKABLE void closeWindow();
    Q_INVOKABLE void startSystemDrag();

    bool nativeEventFilter(const QByteArray &eventType, void *message, qintptr *result) override;

signals:
    void titleBarHeightChanged();
    void rightExcludeWidthChanged();
    void leftExcludeWidthChanged();
    void isMaximizedChanged();
    void mouseBackPressed();
    void mouseForwardPressed();

private:
    QWindow *m_window = nullptr;
    void *m_hwnd = nullptr;
    int m_titleBarHeight = 36;
    int m_rightExcludeWidth = 220;
    int m_leftExcludeWidth = 0;
    bool m_isMaximized = false;
};
