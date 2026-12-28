#pragma once

#include <QMap>
#include <QObject>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

class CalendarNotes : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantMap allNotes READ allNotes NOTIFY notesChanged)
    Q_PROPERTY(QVariantList upcomingPlans READ upcomingPlans NOTIFY notesChanged)
public:
    explicit CalendarNotes(QObject *parent = nullptr);

    QVariantMap allNotes() const;
    QVariantList upcomingPlans() const;

    Q_INVOKABLE QVariantList notesForDate(const QString &dateKey) const;
    Q_INVOKABLE bool hasNotes(const QString &dateKey) const;
    Q_INVOKABLE void addNote(const QString &dateKey, const QString &text);
    Q_INVOKABLE void removeNote(const QString &dateKey, int index);

signals:
    void notesChanged();

private:
    QString notesPath() const;
    void load();
    void save() const;

    QMap<QString, QStringList> m_notes;
};
