#pragma once

#include <QTimer>
#include <windows.h>

class TaskbarManager {
public:
    TaskbarManager();
    ~TaskbarManager();

    void setHidden(bool hide);
    void restore();

private:
    void enforceHidden();

    bool m_hidden = false;
    bool m_hasOrigWorkArea = false;
    RECT m_origWorkArea{};
    QTimer m_guardTimer;
};
