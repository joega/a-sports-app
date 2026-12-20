#pragma once

#include <QColor>
#include <QString>

// A single catalog for the profile, picker and local image provider.
struct SceneTreatment {
    const char *id;
    const char *label;
    int saturation;
    int opacity;
    QRgb base;
    bool sepia = false;

    QRgb apply(QRgb pixel) const {
        const int r = qRed(pixel), g = qGreen(pixel), b = qBlue(pixel);
        // The sRGB luminance weights used by the preview's saturation filter.
        const int gray = (213 * r + 715 * g + 72 * b + 500) / 1000;
        const auto channel = [&](int color, int under, int warm) {
            const int tinted = sepia ? qMin(25500, gray * warm)
                                     : gray * (100 - saturation) + color * saturation;
            return (tinted * opacity + under * (100 - opacity) * 100 + 5000) / 10000;
        };
        // Channel gains for 70% sepia followed by 125% saturation on grayscale.
        return qRgba(channel(r, qRed(base), 127), channel(g, qGreen(base), 114),
                     channel(b, qBlue(base), 91), qAlpha(pixel));
    }
};

inline constexpr SceneTreatment sceneTreatments[] = {
    {"soft-dusk", "Soft dusk", 45, 72, 0x0d1e33},
    {"original", "Original", 100, 100, 0x091623},
    {"dimmed", "Dimmed", 100, 48, 0x071424},
    {"warm-sepia", "Warm sepia", 0, 72, 0x201b20, true},
    {"blue-hour", "Blue hour", 6, 54, 0x123963},
    {"monochrome", "Black & white", 0, 78, 0x141414},
};

inline const SceneTreatment *sceneTreatment(const QString &id) {
    for (const auto &look : sceneTreatments)
        if (id == QLatin1String(look.id))
            return &look;
    return nullptr;
}
