import QtQuick
import QtQuick.Layouts
import "../../../theme"
import "../../../services"
import "../.."

// SettingsSlider — Clean, minimalist slider control for Settings app rows.
// Wraps DeloSlider for unified LTR layout, throttled updates, and keyboard navigation.
DeloSlider {
    id: root

    Layout.fillWidth: true
    Layout.minimumWidth: 120
    Layout.preferredWidth: 160
    showValueLabel: true
}
