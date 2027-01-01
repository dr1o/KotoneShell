#pragma once

#include <QObject>
#include <QString>
#include <QStringList>
#include <QVariantList>

class BatchRenamer : public QObject {
    Q_OBJECT
    Q_PROPERTY(QVariantList previewRows READ previewRows NOTIFY previewChanged)
    Q_PROPERTY(int changedCount READ changedCount NOTIFY previewChanged)
    Q_PROPERTY(int conflictCount READ conflictCount NOTIFY previewChanged)
    Q_PROPERTY(QString regexError READ regexError NOTIFY previewChanged)

public:
    explicit BatchRenamer(QObject *parent = nullptr);

    QVariantList previewRows() const { return m_previewRows; }
    int changedCount() const { return m_changedCount; }
    int conflictCount() const { return m_conflictCount; }
    QString regexError() const { return m_regexError; }

    Q_INVOKABLE void setTargets(const QStringList &paths);
    Q_INVOKABLE void computePreview(const QString &findText,
                                    const QString &replaceText,
                                    bool useRegex,
                                    const QString &prefix,
                                    const QString &suffix,
                                    int counterStart,
                                    int counterPad,
                                    const QString &caseMode,
                                    bool preserveExt);
    Q_INVOKABLE QVariantList buildRenamePairs() const;

signals:
    void previewChanged();

private:
    QStringList m_targets;
    QVariantList m_previewRows;
    int m_changedCount = 0;
    int m_conflictCount = 0;
    QString m_regexError;
};
