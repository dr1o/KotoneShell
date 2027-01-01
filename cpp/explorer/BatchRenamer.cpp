#include "BatchRenamer.h"
#include "FastDirModel.h"

#include <QFileInfo>
#include <QHash>
#include <QRegularExpression>

namespace {

QString applyCaseTransform(const QString &s, const QString &mode) {
    if (mode == QLatin1String("lower")) return s.toLower();
    if (mode == QLatin1String("upper")) return s.toUpper();
    if (mode == QLatin1String("title")) {
        QString out = s.toLower();
        bool capNext = true;
        for (int i = 0; i < out.size(); ++i) {
            if (out[i].isLetterOrNumber()) {
                if (capNext) {
                    out[i] = out[i].toUpper();
                    capNext = false;
                }
            } else {
                capNext = true;
            }
        }
        return out;
    }
    return s;
}

} // namespace

BatchRenamer::BatchRenamer(QObject *parent)
    : QObject(parent) {}

void BatchRenamer::setTargets(const QStringList &paths) {
    m_targets = paths;
    computePreview(QString(), QString(), false, QString(), QString(), 1, 3, QStringLiteral("keep"), true);
}

void BatchRenamer::computePreview(const QString &findText,
                                  const QString &replaceText,
                                  bool useRegex,
                                  const QString &prefix,
                                  const QString &suffix,
                                  int counterStart,
                                  int counterPad,
                                  const QString &caseMode,
                                  bool preserveExt) {
    m_previewRows.clear();
    m_changedCount = 0;
    m_conflictCount = 0;
    m_regexError.clear();

    QRegularExpression rx;
    if (useRegex && !findText.isEmpty()) {
        rx.setPattern(findText);
        if (!rx.isValid()) {
            m_regexError = rx.errorString();
        }
    }

    const int pad = qBound(1, counterPad, 6);
    QHash<QString, int> seenNewPaths;
    QVariantList rows;
    rows.reserve(m_targets.size());

    for (int i = 0; i < m_targets.size(); ++i) {
        const QString oldPath = FastDirModel::normalizePath(m_targets[i]);
        const QFileInfo fi(oldPath);
        const bool isDir = fi.isDir();
        const QString oldName = fi.fileName();
        const QString parentDir = fi.absolutePath();

        QString stem = oldName;
        QString ext;
        if (preserveExt && !isDir) {
            const int dot = oldName.lastIndexOf(QLatin1Char('.'));
            if (dot > 0) {
                stem = oldName.left(dot);
                ext = oldName.mid(dot);
            }
        }

        const QString numStr = QString::number(counterStart + i).rightJustified(pad, QLatin1Char('0'));
        auto expandTokens = [&](QString s) -> QString {
            s.replace(QStringLiteral("{n}"), numStr);
            s.replace(QStringLiteral("{name}"), stem);
            return s;
        };

        QString nextStem = stem;
        if (!findText.isEmpty()) {
            if (useRegex) {
                if (rx.isValid()) {
                    nextStem.replace(rx, expandTokens(replaceText));
                }
            } else {
                nextStem.replace(findText, expandTokens(replaceText), Qt::CaseInsensitive);
            }
        }

        nextStem = expandTokens(prefix) + nextStem + expandTokens(suffix);
        nextStem = applyCaseTransform(nextStem, caseMode);

        // Sanitize illegal Windows filename chars
        static const QString illegal = QStringLiteral("<>:\"/\\|?*");
        for (QChar ch : illegal) nextStem.remove(ch);
        nextStem = nextStem.trimmed();
        if (nextStem.isEmpty()) nextStem = stem;

        const QString newName = nextStem + ext;
        const QString newPath = parentDir.endsWith(QLatin1Char('\\'))
            ? (parentDir + newName)
            : (parentDir + QLatin1Char('\\') + newName);

        const bool changed = (oldName != newName);
        if (changed) ++m_changedCount;

        const QString key = newPath.toLower();
        seenNewPaths[key] = seenNewPaths.value(key, 0) + 1;

        rows.push_back(QVariantMap{
            {QStringLiteral("oldPath"), oldPath},
            {QStringLiteral("newPath"), newPath},
            {QStringLiteral("oldName"), oldName},
            {QStringLiteral("newName"), newName},
            {QStringLiteral("changed"), changed},
            {QStringLiteral("conflict"), false}
        });
    }

    // Mark duplicate destination collisions
    for (int i = 0; i < rows.size(); ++i) {
        QVariantMap m = rows[i].toMap();
        const QString key = m.value(QStringLiteral("newPath")).toString().toLower();
        if (seenNewPaths.value(key, 0) > 1) {
            m.insert(QStringLiteral("conflict"), true);
            rows[i] = m;
            ++m_conflictCount;
        }
    }

    m_previewRows = std::move(rows);
    emit previewChanged();
}

QVariantList BatchRenamer::buildRenamePairs() const {
    QVariantList out;
    if (m_conflictCount > 0 || !m_regexError.isEmpty()) return out;
    for (const auto &v : m_previewRows) {
        const QVariantMap m = v.toMap();
        if (m.value(QStringLiteral("changed")).toBool()) {
            out.push_back(QVariantMap{
                {QStringLiteral("oldPath"), m.value(QStringLiteral("oldPath"))},
                {QStringLiteral("newPath"), m.value(QStringLiteral("newPath"))}
            });
        }
    }
    return out;
}
