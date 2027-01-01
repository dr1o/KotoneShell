cmake_minimum_required(VERSION 3.22)
project(KotoneShell VERSION 2.0.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

find_package(Qt6 REQUIRED COMPONENTS
    Core
    Gui
    Widgets
    Qml
    Quick
    Quick3D
    Network
)

set(KOTONE_SOURCES
    src/main.cpp
    src/SettingsStore.h
    src/SettingsStore.cpp
    src/ShellController.h
    src/ShellController.cpp
    src/WindowHelper.h
    src/WindowHelper.cpp
    src/TaskbarManager.h
    src/TaskbarManager.cpp
    src/MemoryHelper.h
    src/MemoryHelper.cpp
    src/GlobalHotkeys.h
    src/GlobalHotkeys.cpp
    src/WinKeyHook.h
    src/WinKeyHook.cpp
    src/WindowEvents.h
    src/WindowEvents.cpp
    src/SfxManager.h
    src/SfxManager.cpp
    src/CalendarNotes.h
    src/CalendarNotes.cpp
    src/HardwareControl.h
    src/HardwareControl.cpp
    src/Snipper.h
    src/Snipper.cpp
    src/ClipboardVault.h
    src/ClipboardVault.cpp
    src/TaskManager.h
    src/TaskManager.cpp
    src/AudioDisplay.h
    src/AudioDisplay.cpp
    src/OsdMonitor.h
    src/OsdMonitor.cpp
    src/AppScanner.h
    src/AppScanner.cpp
    src/UniversalSearch.h
    src/UniversalSearch.cpp
    src/ActiveWindows.h
    src/ActiveWindows.cpp
    src/NetworkBackend.h
    src/NetworkBackend.cpp
    src/Notifications.h
    src/Notifications.cpp
    src/MediaPlayer.h
    src/MediaPlayer.cpp
    src/WalkmanDevice.h
    src/WalkmanDevice.cpp
    src/BatteryParty.h
    src/BatteryParty.cpp
    src/FuukaBrain.h
    src/FuukaBrain.cpp
)

add_executable(KotoneShell WIN32 ${KOTONE_SOURCES})

target_compile_definitions(KotoneShell PRIVATE
    UNICODE
    _UNICODE
    NOMINMAX
    WIN32_LEAN_AND_MEAN
)

target_link_libraries(KotoneShell PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Widgets
    Qt6::Qml
    Qt6::Quick
    Qt6::Quick3D
    Qt6::Network
    winmm
    user32
    gdi32
    shell32
    ole32
    oleaut32
    uuid
    psapi
    powrprof
    iphlpapi
    ws2_32
    dwmapi
    advapi32
    shlwapi
    wbemuuid
    setupapi
)

# ==============================================================================
# KotoneExplorer — Standalone Native C++20 + Qt 6.12 P3R File Explorer
# ==============================================================================
set(EXPLORER_SOURCES
    explorer/explorer_main.cpp
    explorer/KotoneLoopPlayer.h
    explorer/KotoneLoopPlayer.cpp
    explorer/FastDirModel.h
    explorer/FastDirModel.cpp
    explorer/ExplorerController.h
    explorer/ExplorerController.cpp
    explorer/FramelessWindowHelper.h
    explorer/FramelessWindowHelper.cpp
    explorer/ShellThumbProvider.h
    explorer/ShellThumbProvider.cpp
    explorer/PreviewInspector.h
    explorer/PreviewInspector.cpp
    explorer/FileOpsQueue.h
    explorer/FileOpsQueue.cpp
    explorer/FastSearchEngine.h
    explorer/FastSearchEngine.cpp
    explorer/WinShellBridge.h
    explorer/WinShellBridge.cpp
    explorer/BatchRenamer.h
    explorer/BatchRenamer.cpp
    src/SettingsStore.h
    src/SettingsStore.cpp
    src/SfxManager.h
    src/SfxManager.cpp
)

add_executable(KotoneExplorer WIN32 ${EXPLORER_SOURCES})

target_compile_definitions(KotoneExplorer PRIVATE
    UNICODE
    _UNICODE
    NOMINMAX
    WIN32_LEAN_AND_MEAN
)

target_link_libraries(KotoneExplorer PRIVATE
    Qt6::Core
    Qt6::Gui
    Qt6::Widgets
    Qt6::Qml
    Qt6::Quick
    winmm
    user32
    gdi32
    shell32
    ole32
    uuid
    dwmapi
    shlwapi
)
