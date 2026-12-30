#!/usr/bin/env bash
# Optional native panel check in a running Omarchy session. No settings writes.
set -euo pipefail
plugin_dir="$(cd -- "$(dirname -- "$0")/.." && pwd)"
check_dir="$(mktemp -d)"
trap 'rm -rf -- "$check_dir"' EXIT
shell_dir="${OMARCHY_PATH:-/usr/share/omarchy}/shell"
ln -s "$shell_dir/Commons" "$check_dir/Commons"
ln -s "$shell_dir/Ui" "$check_dir/Ui"
mkdir "$check_dir/Plugin"
mkdir "$check_dir/bin"
cat > "$check_dir/bin/omarchy" <<'SH'
#!/usr/bin/env bash
set -eu
case "$*" in
    'bar move io.github.austinwilkerson.augustan --section right --index 0')
        echo 'Fixture move rejected' >&2
        exit 1
        ;;
    'bar move io.github.austinwilkerson.augustan --section left --index 0')
        sleep 5
        exit 0
        ;;
    'bar move io.github.austinwilkerson.augustan --after omarchy.clock') exit 0 ;;
    *) echo 'Unexpected placement command' >&2; exit 2 ;;
esac
SH
chmod +x "$check_dir/bin/omarchy"
cp "$plugin_dir/"{Augustan.qml,Model.js,Quotes.js,quotes.json,PlainText.qml,SettingRow.qml} "$check_dir/Plugin/"
cp -r "$plugin_dir/i18n" "$check_dir/Plugin/"
# Expose the real lazy panel in the fixture copy only.
sed -i '/^[[:space:]]*id: root$/a\    property alias testPanel: panel' "$check_dir/Plugin/Augustan.qml"
cat > "$check_dir/shell.qml" <<'QML'
import QtQuick
import Quickshell
import qs.Commons as Commons
import "Plugin" as Plugin

ShellRoot {
    Plugin.Augustan {
        id: calendar
        manageIpc: false
        settings: ({placement: "left", format: "date-time"})
        liveLayout: ({center: ["omarchy.clock", calendar.moduleName]})
    }
    Plugin.PlainText { id: label; text: '<img src="https://example.invalid/test">' }
    Plugin.SettingRow { id: row; label: "Theme check"; width: 300 }
    Timer {
        interval: 600; running: true
        onTriggered: {
            calendar.now = new Date(2023, 11, 26, 12)
            calendar.goToToday()
            calendar.selectDay(calendar.selectedDay)
            calendar.now = new Date(2023, 11, 27, 12)
            if (calendar.viewMode !== "browsing" || calendar.viewYear !== 2023 || calendar.selectedDay !== 6)
                throw new Error("Browsing today's date moved at rollover")
            calendar.moveMonth(1)
            if (calendar.viewYear !== 2024 || calendar.viewMonth !== 0 || calendar.selectedDay !== 6)
                throw new Error("Festival navigation failed")
            calendar.open()
            if (!calendar.opened || calendar.editing || calendar.viewMode !== "today" || calendar.selectedDay !== 1)
                throw new Error("Open did not select today")
            calendar.now = new Date(2023, 11, 28, 12)
            if (calendar.viewYear !== 2024 || calendar.viewMonth !== 0 || calendar.selectedDay !== 2)
                throw new Error("Today did not follow rollover")
            calendar.place("right")
            if (calendar.placementState !== "moving") throw new Error("Missing placement progress")
            calendar.editing = true
            var palette = Object.assign({}, Commons.Color.shellValues)
            palette["popups.text"] = "#123456"
            Commons.Color.shellValues = palette
            Qt.callLater(function() {
                if (String(calendar.fg) !== "#123456" || String(label.color) !== "#123456")
                    throw new Error("Popup theme binding failed")
                if (label.textFormat !== Text.PlainText) throw new Error("Markup interpreted")
                finish.start()
            })
        }
    }
    Timer {
        id: finish; interval: 300
        onTriggered: {
            if (!calendar.testPanel.loadedContent || calendar.testPanel.loadedContentHeight <= 0)
                throw new Error("Lazy calendar content did not load")
            calendar.editing = false
            calendar.close()
            if (calendar.opened) throw new Error("Close failed")
            if (calendar.placementState !== "failed" || calendar.placementError !== "Fixture move rejected"
                || calendar.actualPlacement !== "centerEnd" || calendar.settings.placement !== "left")
                throw new Error("Rejected move changed actual layout or legacy settings")
            calendar.liveLayout = ({center: ["omarchy.clock"], right: [calendar.moduleName]})
            if (calendar.placementError || calendar.actualPlacement !== "right")
                throw new Error("Late acknowledged move did not reconcile")
            calendar.place("centerEnd")
            calendar.liveLayout = ({center: ["omarchy.clock", calendar.moduleName]})
            verifyPlacement.start()
        }
    }
    Timer {
        id: verifyPlacement; interval: 250
        onTriggered: {
            if (calendar.placementState !== "idle" || calendar.placementError || calendar.actualPlacement !== "centerEnd" || calendar.settings.placement !== "left")
                throw new Error("Successful move did not follow observed layout")
            calendar.placementTimeoutMs = 200
            calendar.place("left")
            if (calendar.placementState !== "moving") throw new Error("Missing hung placement progress")
            verifyTimeout.start()
        }
    }
    Timer {
        id: verifyTimeout; interval: 400
        onTriggered: {
            if (calendar.placementState !== "failed" || calendar.actualPlacement !== "centerEnd" || calendar.settings.placement !== "left")
                throw new Error("Hung move did not time out without changing layout")
            calendar.liveLayout = ({center: ["omarchy.clock"], left: [calendar.moduleName]})
            if (calendar.placementError || calendar.actualPlacement !== "left" || calendar.besideClock)
                throw new Error("Late move after timeout did not reconcile")
            console.log("AUGUSTAN_PANEL_THEME_AND_NAVIGATION_OK")
            Qt.quit()
        }
    }
}
QML
PATH="$check_dir/bin:$PATH" timeout 15 quickshell -p "$check_dir" --no-duplicate > "$check_dir/check.log" 2>&1 || { cat "$check_dir/check.log"; exit 1; }
cat "$check_dir/check.log"
rg -q 'AUGUSTAN_PANEL_THEME_AND_NAVIGATION_OK' "$check_dir/check.log"
if rg -q 'TypeError|ReferenceError|Unable to assign|Failed to load configuration|Error:' "$check_dir/check.log"; then
    exit 1
fi
