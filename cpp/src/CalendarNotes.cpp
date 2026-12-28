#include "CalendarNotes.h"
#include "SettingsStore.h"

#include <QDate>
#include <QDir>
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

CalendarNotes::CalendarNotes(QObject *parent) : QObject(parent) {
    load();
}

QString CalendarNotes::notesPath() const {
    return QDir(SettingsStore::rootDir()).filePath(QStringLiteral("calendar_notes.json"));
}

void CalendarNotes::load() {
    m_notes.clear();
    QFile f(notesPath());
    if (!f.open(QIODevice::ReadOnly)) return;
    const auto doc = QJsonDocument::fromJson(f.readAll());
    if (!doc.isObject()) return;
    const QJsonObject obj = doc.object();
    for (auto it = obj.constBegin(); it != obj.constEnd(); ++it) {
        if (!it.value().isArray()) continue;
        QStringList items;
        for (const auto &v : it.value().toArray()) {
            const QString s = v.toString().trimmed();
            if (!s.isEmpty()) items.push_back(s);
        }
        if (!items.isEmpty()) m_notes.insert(it.key(), items);
    }
}

void CalendarNotes::save() const {
    QJsonObject obj;
    for (auto it = m_notes.constBegin(); it != m_notes.constEnd(); ++it) {
        QJsonArray arr;
        for (const QString &s : it.value()) arr.push_back(s);
        obj.insert(it.key(), arr);
    }
    QFile f(notesPath());
    if (f.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        f.write(QJsonDocument(obj).toJson(QJsonDocument::Indented));
    }
}

QVariantMap CalendarNotes::allNotes() const {
    QVariantMap out;
    for (auto it = m_notes.constBegin(); it != m_notes.constEnd(); ++it) {
        QVariantList l;
        for (const QString &s : it.value()) l.push_back(s);
        out.insert(it.key(), l);
    }
    return out;
}

QVariantList CalendarNotes::upcomingPlans() const {
    const QString todayIso = QDate::currentDate().toString(Qt::ISODate);
    QVariantList out;
    for (auto it = m_notes.constBegin(); it != m_notes.constEnd(); ++it) {
        if (it.key() < todayIso) continue;
        const QStringList parts = it.key().split('-');
        const QString shortDate = (parts.size() == 3)
            ? QStringLiteral("%1/%2").arg(parts[1].toInt()).arg(parts[2].toInt())
            : it.key();
        const QStringList &list = it.value();
        for (int i = 0; i < list.size(); ++i) {
            out.push_back(QVariantMap{
                {QStringLiteral("dateKey"), it.key()},
                {QStringLiteral("shortDate"), shortDate},
                {QStringLiteral("text"), list[i]},
                {QStringLiteral("index"), i},
            });
            if (out.size() >= 4) return out;
        }
    }
    return out;
}

QVariantList CalendarNotes::notesForDate(const QString &dateKey) const {
    QVariantList out;
    for (const QString &s : m_notes.value(dateKey)) out.push_back(s);
    return out;
}

bool CalendarNotes::hasNotes(const QString &dateKey) const {
    return !m_notes.value(dateKey).isEmpty();
}

void CalendarNotes::addNote(const QString &dateKey, const QString &text) {
    const QString clean = text.trimmed();
    if (dateKey.isEmpty() || clean.isEmpty()) return;
    m_notes[dateKey].push_back(clean);
    save();
    emit notesChanged();
}

void CalendarNotes::removeNote(const QString &dateKey, int index) {
    auto it = m_notes.find(dateKey);
    if (it == m_notes.end() || index < 0 || index >= it->size()) return;
    it->removeAt(index);
    if (it->isEmpty()) m_notes.erase(it);
    save();
    emit notesChanged();
}
