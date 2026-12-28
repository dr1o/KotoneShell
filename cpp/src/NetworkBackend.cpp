#include "NetworkBackend.h"

#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QRegularExpression>
#include <QSet>
#include <QTemporaryFile>
#include <algorithm>
#include <thread>
#include <winsock2.h>
#include <ws2tcpip.h>
#include <iphlpapi.h>
#include <windows.h>
#include <shellapi.h>

static const QString kWarpCli = QStringLiteral("C:/Program Files/Cloudflare/Cloudflare WARP/warp-cli.exe");

static QString runHidden(const QString &program, const QStringList &args, int timeoutMs = 4500) {
    QProcess p;
    p.start(program, args);
    if (!p.waitForFinished(timeoutMs)) {
        p.kill();
        return {};
    }
    return QString::fromUtf8(p.readAllStandardOutput()) + QLatin1Char('\n') + QString::fromUtf8(p.readAllStandardError());
}

NetworkBackend::NetworkBackend(QObject *parent) : QObject(parent) {
    m_warpAvailable = QFileInfo::exists(kWarpCli);
}

void NetworkBackend::setStatus(const QString &msg) {
    QMetaObject::invokeMethod(this, [this, msg]() {
        if (m_statusMsg != msg) {
            m_statusMsg = msg;
            emit statusChanged();
        }
    }, Qt::QueuedConnection);
}

void NetworkBackend::requestScan() {
    if (m_busy.exchange(true)) return;
    setStatus(QStringLiteral("Scanning wireless signals..."));
    std::thread(&NetworkBackend::scanWorker, this).detach();
}

void NetworkBackend::queryWarp() {
    const bool avail = QFileInfo::exists(kWarpCli);
    bool conn = false;
    QString st = QStringLiteral("Not Installed");
    if (avail) {
        const QString low = runHidden(kWarpCli, {QStringLiteral("status")}, 2500).toLower();
        if (low.contains(QLatin1String("connected")) && !low.contains(QLatin1String("disconnected"))) {
            conn = true; st = QStringLiteral("Connected");
        } else if (low.contains(QLatin1String("connecting"))) {
            st = QStringLiteral("Connecting...");
        } else {
            st = QStringLiteral("Disconnected");
        }
    }
    QMetaObject::invokeMethod(this, [this, avail, conn, st]() {
        m_warpAvailable = avail;
        m_warpConnected = conn;
        m_warpStatus = st;
        emit warpChanged();
    }, Qt::QueuedConnection);
}

void NetworkBackend::queryLan() {
    ULONG bufLen = 15000;
    std::vector<BYTE> buf(bufLen);
    auto *addrs = reinterpret_cast<PIP_ADAPTER_ADDRESSES>(buf.data());
    if (GetAdaptersAddresses(AF_INET, GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST | GAA_FLAG_SKIP_DNS_SERVER,
                             nullptr, addrs, &bufLen) == ERROR_BUFFER_OVERFLOW) {
        buf.resize(bufLen);
        addrs = reinterpret_cast<PIP_ADAPTER_ADDRESSES>(buf.data());
    }
    bool lanUp = false;
    QString lanName = QStringLiteral("Ethernet");
    QString lanSum = QStringLiteral("No Wired Adapter");
    if (GetAdaptersAddresses(AF_INET, GAA_FLAG_SKIP_ANYCAST | GAA_FLAG_SKIP_MULTICAST | GAA_FLAG_SKIP_DNS_SERVER,
                             nullptr, addrs, &bufLen) == NO_ERROR) {
        for (auto *a = addrs; a; a = a->Next) {
            if (a->IfType != IF_TYPE_ETHERNET_CSMACD) continue;
            const QString fname = QString::fromWCharArray(a->FriendlyName);
            const QString low = fname.toLower();
            if (low.contains(QLatin1String("vethernet")) || low.contains(QLatin1String("vmware")) ||
                low.contains(QLatin1String("virtual")) || low.contains(QLatin1String("bluetooth")) ||
                low.contains(QLatin1String("warp"))) continue;
            if (a->OperStatus == IfOperStatusUp) {
                QString ip;
                for (auto *ua = a->FirstUnicastAddress; ua; ua = ua->Next) {
                    if (ua->Address.lpSockaddr->sa_family == AF_INET) {
                        char ipBuf[64]{};
                        auto *sin = reinterpret_cast<sockaddr_in *>(ua->Address.lpSockaddr);
                        inet_ntop(AF_INET, &sin->sin_addr, ipBuf, sizeof(ipBuf));
                        const QString cand = QString::fromLatin1(ipBuf);
                        if (!cand.startsWith(QLatin1String("169.254."))) { ip = cand; break; }
                    }
                }
                const quint64 mbps = a->TransmitLinkSpeed / 1000000ULL;
                lanUp = true;
                lanName = fname;
                lanSum = ip.isEmpty() ? QStringLiteral("%1 Mbps").arg(mbps) : QStringLiteral("%1 Mbps · %2").arg(mbps).arg(ip);
                break;
            } else {
                lanName = fname;
                lanSum = QStringLiteral("Cable Unplugged");
            }
        }
    }
    QMetaObject::invokeMethod(this, [this, lanUp, lanName, lanSum]() {
        m_lanConnected = lanUp;
        m_lanName = lanName;
        m_lanSummary = lanSum;
    }, Qt::QueuedConnection);
}

void NetworkBackend::queryRadios() {
    const QString ps = QStringLiteral(
        "Add-Type -AssemblyName System.Runtime.WindowsRuntime; "
        "$null = [Windows.Devices.Radios.Radio,Windows.System.Devices,ContentType=WindowsRuntime]; "
        "$asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]; "
        "$t = $asTask.MakeGenericMethod([System.Collections.Generic.IReadOnlyList[Windows.Devices.Radios.Radio]]).Invoke($null, @([Windows.Devices.Radios.Radio]::GetRadiosAsync())); "
        "$t.Wait(); "
        "$t.Result | ForEach-Object { Write-Output ($_.Kind.ToString() + '=' + $_.State.ToString()) }");
    const QString out = runHidden(QStringLiteral("powershell"), {QStringLiteral("-NoProfile"), QStringLiteral("-WindowStyle"), QStringLiteral("Hidden"), QStringLiteral("-Command"), ps}, 3500);
    bool wOn = m_wifiOn, bOn = m_bluetoothOn;
    for (const QString &line : out.split('\n')) {
        if (line.contains(QLatin1String("WiFi="))) wOn = line.contains(QLatin1String("=On"));
        if (line.contains(QLatin1String("Bluetooth="))) bOn = line.contains(QLatin1String("=On"));
    }
    QMetaObject::invokeMethod(this, [this, wOn, bOn]() {
        if (wOn != m_wifiOn || bOn != m_bluetoothOn) {
            m_wifiOn = wOn; m_bluetoothOn = bOn;
            emit radiosChanged();
        }
    }, Qt::QueuedConnection);
}

void NetworkBackend::setRadio(bool isWifi, bool turnOn) {
    std::thread([this, isWifi, turnOn]() {
        const QString kind = isWifi ? QStringLiteral("WiFi") : QStringLiteral("Bluetooth");
        const QString state = turnOn ? QStringLiteral("On") : QStringLiteral("Off");
        const QString ps = QStringLiteral(
            "Add-Type -AssemblyName System.Runtime.WindowsRuntime; "
            "$null = [Windows.Devices.Radios.Radio,Windows.System.Devices,ContentType=WindowsRuntime]; "
            "$asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]; "
            "$t = $asTask.MakeGenericMethod([System.Collections.Generic.IReadOnlyList[Windows.Devices.Radios.Radio]]).Invoke($null, @([Windows.Devices.Radios.Radio]::GetRadiosAsync())); "
            "$t.Wait(); "
            "foreach ($r in $t.Result) { if ($r.Kind.ToString() -eq '%1') { $op = $r.SetStateAsync([Windows.Devices.Radios.RadioState]::%2); Start-Sleep -Milliseconds 350; break } }").arg(kind, state);
        runHidden(QStringLiteral("powershell"), {QStringLiteral("-NoProfile"), QStringLiteral("-WindowStyle"), QStringLiteral("Hidden"), QStringLiteral("-Command"), ps}, 4000);
        QMetaObject::invokeMethod(this, [this, isWifi, turnOn]() {
            if (isWifi) m_wifiOn = turnOn; else m_bluetoothOn = turnOn;
            emit radiosChanged();
            if (isWifi) { m_busy.store(false); requestScan(); }
        }, Qt::QueuedConnection);
    }).detach();
}

void NetworkBackend::toggleWifiRadio() { setRadio(true, !m_wifiOn); }
void NetworkBackend::toggleBluetoothRadio() { setRadio(false, !m_bluetoothOn); }

void NetworkBackend::scanWorker() {
    queryRadios();
    queryWarp();
    queryLan();

    const QString ifaceOut = runHidden(QStringLiteral("netsh"), {QStringLiteral("wlan"), QStringLiteral("show"), QStringLiteral("interfaces")});
    QString curSsid, radio, band;
    int curSig = 0;
    static const QRegularExpression reSsid(QStringLiteral(R"(^\s*SSID\s*:\s*(.+)$)"));
    static const QRegularExpression reSig(QStringLiteral(R"(^\s*Signal\s*:\s*(\d+)%)"));
    static const QRegularExpression reRad(QStringLiteral(R"(^\s*Radio type\s*:\s*(.+)$)"));
    static const QRegularExpression reCh(QStringLiteral(R"(^\s*Channel\s*:\s*(\d+))"));
    for (const QString &ln : ifaceOut.split('\n')) {
        if (!ln.contains(QLatin1String("BSSID"))) {
            if (auto m = reSsid.match(ln); m.hasMatch()) curSsid = m.captured(1).trimmed();
        }
        if (auto m = reSig.match(ln); m.hasMatch()) curSig = m.captured(1).toInt();
        if (auto m = reRad.match(ln); m.hasMatch()) radio = m.captured(1).trimmed();
        if (auto m = reCh.match(ln); m.hasMatch()) band = m.captured(1).toInt() >= 36 ? QStringLiteral("5 GHz") : QStringLiteral("2.4 GHz");
    }

    const QString profOut = runHidden(QStringLiteral("netsh"), {QStringLiteral("wlan"), QStringLiteral("show"), QStringLiteral("profiles")});
    QSet<QString> saved;
    for (const QString &ln : profOut.split('\n')) {
        if (ln.contains(QLatin1String("All User Profile")) || ln.contains(QLatin1String("Profil"))) {
            const QString p = ln.section(':', 1).trimmed();
            if (!p.isEmpty()) saved.insert(p);
        }
    }

    const QString netOut = runHidden(QStringLiteral("netsh"), {QStringLiteral("wlan"), QStringLiteral("show"), QStringLiteral("networks"), QStringLiteral("mode=bssid")});
    QMap<QString, QVariantMap> map;
    QString curName;
    static const QRegularExpression reNet(QStringLiteral(R"(^\s*SSID\s+\d+\s*:\s*(.*)$)"));
    static const QRegularExpression reAuth(QStringLiteral(R"(^\s*Authentication\s*:\s*(.+)$)"));
    for (const QString &ln : netOut.split('\n')) {
        if (auto m = reNet.match(ln); m.hasMatch()) {
            curName = m.captured(1).trimmed();
            if (!curName.isEmpty() && !map.contains(curName)) {
                map.insert(curName, QVariantMap{
                    {QStringLiteral("ssid"), curName},
                    {QStringLiteral("signal"), 0},
                    {QStringLiteral("auth"), QStringLiteral("WPA2-Personal")},
                    {QStringLiteral("secured"), true},
                    {QStringLiteral("saved"), saved.contains(curName)},
                    {QStringLiteral("connected"), curName == curSsid},
                });
            }
            continue;
        }
        if (curName.isEmpty() || !map.contains(curName)) continue;
        if (auto m = reAuth.match(ln); m.hasMatch()) {
            const QString a = m.captured(1).trimmed();
            map[curName].insert(QStringLiteral("auth"), a);
            map[curName].insert(QStringLiteral("secured"), !a.toLower().contains(QLatin1String("open")));
        }
        if (auto m = reSig.match(ln); m.hasMatch()) {
            const int s = m.captured(1).toInt();
            if (s > map[curName].value(QStringLiteral("signal")).toInt()) map[curName].insert(QStringLiteral("signal"), s);
        }
    }

    QVariantList nets;
    for (const auto &v : map) nets.push_back(v);
    std::sort(nets.begin(), nets.end(), [](const QVariant &a, const QVariant &b) {
        const auto ma = a.toMap(), mb = b.toMap();
        if (ma[QStringLiteral("connected")].toBool() != mb[QStringLiteral("connected")].toBool()) return ma[QStringLiteral("connected")].toBool();
        if (ma[QStringLiteral("saved")].toBool() != mb[QStringLiteral("saved")].toBool()) return ma[QStringLiteral("saved")].toBool();
        return ma[QStringLiteral("signal")].toInt() > mb[QStringLiteral("signal")].toInt();
    });
    if (nets.size() > 12) nets.resize(12);

    const QString radioStr = (radio.isEmpty() || band.isEmpty()) ? (radio + band) : (radio + QStringLiteral(" · ") + band);
    QMetaObject::invokeMethod(this, [this, curSsid, curSig, radioStr, nets]() {
        m_connectedSsid = curSsid;
        m_signalPct = curSig;
        m_radioType = radioStr;
        m_networks = nets;
        m_busy.store(false);
        emit snapshotReady();
        setStatus(curSsid.isEmpty() ? QStringLiteral("Not connected to Wi-Fi") : QString());
        if (!nets.isEmpty()) requestDetails(nets.first().toMap().value(QStringLiteral("ssid")).toString());
    }, Qt::QueuedConnection);
}

void NetworkBackend::requestDetails(const QString &ssid) {
    if (ssid.isEmpty()) return;
    std::thread(&NetworkBackend::loadDetailsSync, this, ssid).detach();
}

void NetworkBackend::loadDetailsSync(const QString &ssid) {
    QVariantMap entry;
    for (const QVariant &v : m_networks) {
        if (v.toMap().value(QStringLiteral("ssid")).toString() == ssid) { entry = v.toMap(); break; }
    }
    const bool isConn = entry.value(QStringLiteral("connected")).toBool() || ssid == m_connectedSsid;
    const bool isSaved = entry.value(QStringLiteral("saved")).toBool();
    QString pw;
    if (isSaved || isConn) {
        const QString out = runHidden(QStringLiteral("netsh"), {QStringLiteral("wlan"), QStringLiteral("show"), QStringLiteral("profile"), QStringLiteral("name=") + ssid, QStringLiteral("key=clear")});
        static const QRegularExpression reKey(QStringLiteral(R"(^\s*Key Content\s*:\s*(.+)$)"));
        for (const QString &ln : out.split('\n')) {
            if (auto m = reKey.match(ln); m.hasMatch()) { pw = m.captured(1).trimmed(); break; }
        }
    }
    const QVariantMap det{
        {QStringLiteral("ssid"), ssid},
        {QStringLiteral("connected"), isConn},
        {QStringLiteral("saved"), isSaved},
        {QStringLiteral("auth"), entry.value(QStringLiteral("auth"), QStringLiteral("WPA2-Personal"))},
        {QStringLiteral("signal"), entry.value(QStringLiteral("signal"), isConn ? m_signalPct : 0)},
        {QStringLiteral("ip"), isConn ? m_ipAddress : QStringLiteral("—")},
        {QStringLiteral("radio"), isConn ? m_radioType : QStringLiteral("—")},
        {QStringLiteral("password"), pw},
    };
    QMetaObject::invokeMethod(this, [this, det]() {
        m_selectedDetails = det;
        emit detailsReady();
    }, Qt::QueuedConnection);
}

void NetworkBackend::connectWifi(const QString &ssid, const QString &password) {
    if (ssid.isEmpty()) return;
    setStatus(QStringLiteral("Connecting to %1...").arg(ssid));
    std::thread([this, ssid, password]() {
        if (!password.isEmpty()) {
            const QString xml = QStringLiteral(
                "<?xml version=\"1.0\"?><WLANProfile xmlns=\"http://www.microsoft.com/networking/WLAN/profile/v1\">"
                "<name>%1</name><SSIDConfig><SSID><name>%1</name></SSID></SSIDConfig>"
                "<connectionType>ESS</connectionType><connectionMode>auto</connectionMode>"
                "<MSM><security><authEncryption><authentication>WPA2PSK</authentication><encryption>AES</encryption><useOneX>false</useOneX></authEncryption>"
                "<sharedKey><keyType>passPhrase</keyType><protected>false</protected><keyMaterial>%2</keyMaterial></sharedKey></security></MSM></WLANProfile>")
                .arg(ssid.toHtmlEscaped(), password.toHtmlEscaped());
            QTemporaryFile tf(QDir::tempPath() + QStringLiteral("/p3r_wifi_XXXXXX.xml"));
            if (tf.open()) {
                tf.write(xml.toUtf8());
                tf.flush();
                runHidden(QStringLiteral("netsh"), {QStringLiteral("wlan"), QStringLiteral("add"), QStringLiteral("profile"), QStringLiteral("filename=") + tf.fileName()});
            }
        }
        runHidden(QStringLiteral("netsh"), {QStringLiteral("wlan"), QStringLiteral("connect"), QStringLiteral("name=") + ssid});
        Sleep(1600);
        m_busy.store(false);
        QMetaObject::invokeMethod(this, &NetworkBackend::requestScan, Qt::QueuedConnection);
    }).detach();
}

void NetworkBackend::disconnectWifi() {
    setStatus(QStringLiteral("Disconnecting Wi-Fi..."));
    std::thread([this]() {
        runHidden(QStringLiteral("netsh"), {QStringLiteral("wlan"), QStringLiteral("disconnect")});
        Sleep(700);
        m_busy.store(false);
        QMetaObject::invokeMethod(this, &NetworkBackend::requestScan, Qt::QueuedConnection);
    }).detach();
}

void NetworkBackend::forgetWifi(const QString &ssid) {
    if (ssid.isEmpty()) return;
    setStatus(QStringLiteral("Forgetting %1...").arg(ssid));
    std::thread([this, ssid]() {
        runHidden(QStringLiteral("netsh"), {QStringLiteral("wlan"), QStringLiteral("delete"), QStringLiteral("profile"), QStringLiteral("name=") + ssid});
        Sleep(500);
        m_busy.store(false);
        QMetaObject::invokeMethod(this, &NetworkBackend::requestScan, Qt::QueuedConnection);
    }).detach();
}

void NetworkBackend::toggleWarp() {
    if (!m_warpAvailable) return;
    const QString cmd = m_warpConnected ? QStringLiteral("disconnect") : QStringLiteral("connect");
    std::thread([this, cmd]() {
        runHidden(kWarpCli, {cmd}, 4000);
        Sleep(900);
        queryWarp();
    }).detach();
}

void NetworkBackend::openWindowsSettings(const QString &uri) {
    if (uri.isEmpty()) return;
    std::thread([uri]() {
        ShellExecuteW(nullptr, L"open", uri.toStdWString().c_str(), nullptr, nullptr, SW_SHOWNORMAL);
    }).detach();
}
