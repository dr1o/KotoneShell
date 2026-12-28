#pragma once

#include <windows.h>

class TaskbarManager {
public:
    TaskbarManager();
    ~TaskbarManager();

    void setHidden(bool hide);
    void restore();

private:
    bool m_hidden = false;
    bool m_hasOrigWorkArea = false;
    RECT m_origWorkArea{};
};
