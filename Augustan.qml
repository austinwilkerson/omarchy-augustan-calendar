import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model
import "Quotes.js" as Quotes

Panel {
    id: root
    moduleName: "io.github.austinwilkerson.augustan"
    ipcTarget: moduleName
    property date now: new Date()
    readonly property var today: Model.parts(now)
    property var browsedDate: null
    readonly property string viewMode: browsedDate === null ? "today" : "browsing"
    readonly property var viewDate: browsedDate || today
    readonly property int viewYear: viewDate.year
    readonly property int viewMonth: viewDate.monthIndex
    readonly property int selectedDay: viewDate.day
    property bool editing: false
    property string placementError: ""
    property string requestedPlacement: ""
    property var requestedCommand: null
    property var failedCommand: null
    property int placementSerial: 0
    property bool placementExited: false
    property var liveLayout: bar && bar.layoutConfig ? bar.layoutConfig : null
    readonly property string actualPlacement: Model.barPlacement(liveLayout, moduleName)
    readonly property bool hasCenteredClock: {
        var clock = Model.barLocation(liveLayout, "omarchy.clock");
        return !!clock && clock.section === "center";
    }
    property int placementTimeoutMs: 10000
    property var quoteDays: ({})
    readonly property string quotesPath: decodeURIComponent(String(Qt.resolvedUrl("quotes.json")).replace(/^file:\/\//, ""))
    readonly property string placementState: requestedPlacement ? "moving" : placementError ? "failed" : "idle"
    readonly property bool vertical: bar ? bar.vertical : false
    readonly property string monthSystem: String(setting("monthNames", "disciple"))
    readonly property string activeFormat: String(setting("format", "date-time"))
    readonly property bool showSpecial: setting("specialDays", true) === true
    readonly property bool showHoly: setting("holyDays", true) === true
    readonly property bool showQuotes: setting("quotes", true) === true
    readonly property string selectedTheme: Model.theme(viewMonth, selectedDay)
    readonly property var selectedHolidays: showHoly ? Model.holidays(viewMonth, selectedDay) : []
    readonly property var quote: showQuotes ? Quotes.forDay(quoteDays, viewYear, viewMonth, selectedDay) : null
    readonly property color fg: Commons.Color.popups.text
    readonly property color mutedFg: Qt.alpha(root.fg, 0.62)
    readonly property bool isDark: Commons.Color.popups.background.hslLightness < 0.5
    readonly property string family: bar ? bar.fontFamily : Style.font.family
    readonly property int countDays: Model.daysInMonth(viewYear, viewMonth)
    readonly property string selectedGregorianText: Model.gregorian(root.viewYear, root.viewMonth, root.selectedDay).toLocaleDateString(Qt.locale(Commons.I18n.formatLocale), Locale.LongFormat)
    Translations { id: strings; directory: Qt.resolvedUrl("i18n") }
    readonly property string clockSide: Model.barClockSide(liveLayout, moduleName)
    readonly property bool besideClock: !vertical && (clockSide === "centerBegin" || clockSide === "centerEnd")
    readonly property real outerClockPadding: besideClock ? Style.spaceReal(8.5) : 0
    readonly property bool padLeft: besideClock && (Commons.I18n.rightToLeft ? clockSide === "centerEnd" : clockSide === "centerBegin")
    readonly property bool padRight: besideClock && (Commons.I18n.rightToLeft ? clockSide === "centerBegin" : clockSide === "centerEnd")
    implicitWidth: button.implicitWidth + outerClockPadding
    implicitHeight: button.implicitHeight

    function formatNum(value, decimals) {
        return decimals === undefined ? Commons.I18n.formatNumber(value) : Commons.I18n.formatNumber(value, decimals);
    }
    function scheduleTick() {
        clockTimer.interval = Model.nextTickMs(new Date(), root.activeFormat, root.opened);
        clockTimer.restart();
    }
    function resync() {
        var current = new Date();
        root.now = current;
        clockTimer.interval = Model.nextTickMs(current, root.activeFormat, root.opened);
        clockTimer.restart();
    }
    function save(key, value) {
        var entry = {};
        entry.id = root.moduleName;
        for (var k in root.settings) if (k !== "id" && k !== "placement") entry[k] = root.settings[k];
        if (value === undefined) delete entry[key];
        else entry[key] = value;
        root.settings = entry;
        if (root.bar && root.bar.shell) root.bar.shell.updateEntryInline(root.moduleName, entry);
    }
    function goToToday() { browsedDate = null; }
    function selectDay(day) {
        if (day >= 1 && day <= countDays) browsedDate = {year: viewYear, monthIndex: viewMonth, day: day};
    }
    function moveMonth(delta) {
        var next = Model.stepMonth(viewYear, viewMonth, delta);
        browsedDate = {
            year: next.year,
            monthIndex: next.month,
            day: Math.min(selectedDay, Model.daysInMonth(next.year, next.month))
        };
    }
    function open() { goToToday(); editing = false; root.controller.show(); }
    function place(section) {
        if (requestedPlacement || placement.running || !actualPlacement) return;
        var command = Model.placementCommand(liveLayout, moduleName, section);
        if (!command) return;
        placementError = "";
        failedCommand = null;
        if (Model.placementMatches(liveLayout, moduleName, command)) return;
        placementSerial++;
        requestedPlacement = section;
        requestedCommand = command;
        placementExited = false;
        // Never stage a second placement value in settings. Omarchy commits
        // the layout itself; even a lost IPC reply cannot undo that move.
        placement.command = command;
        placementTimeout.restart();
        placement.running = true;
        if (!placement.running && requestedPlacement)
            finishPlacement(placementDiagnostics.text.trim());
    }
    function finishPlacement(detail) {
        if (!requestedPlacement) return;
        placementTimeout.stop();
        if (!Model.placementMatches(liveLayout, moduleName, requestedCommand)) {
            failedCommand = requestedCommand;
            placementError = detail || strings.t("placementError");
        }
        requestedPlacement = "";
        requestedCommand = null;
        placementExited = false;
    }
    function observePlacement() {
        // The facade can publish its new snapshot after the subprocess exits,
        // or even after a timeout. The layout always wins over exit status.
        if (requestedPlacement && placementExited &&
            Model.placementMatches(liveLayout, moduleName, requestedCommand))
            finishPlacement("");
        if (failedCommand && Model.placementMatches(liveLayout, moduleName, failedCommand)) {
            failedCommand = null;
            placementError = "";
        }
    }
    onLiveLayoutChanged: observePlacement()

    FileView {
        id: quotesFile
        path: root.quotesPath
        printErrors: false
        onLoaded: {
            try { root.quoteDays = JSON.parse(text()); } catch (e) { root.quoteDays = ({}); }
        }
        onLoadFailed: root.quoteDays = ({})
    }

    Process {
        id: placement
        stderr: StdioCollector { id: placementDiagnostics }
        onExited: function(exitCode) {
            if (!root.requestedPlacement) return;
            root.placementExited = true;
            if (exitCode !== 0) root.finishPlacement(placementDiagnostics.text.trim());
            else root.observePlacement();
        }
        onRunningChanged: {
            if (!running && root.requestedPlacement) {
                var serial = root.placementSerial;
                Qt.callLater(function() {
                    if (serial === root.placementSerial && !placement.running &&
                        root.requestedPlacement && !root.placementExited)
                        root.finishPlacement(placementDiagnostics.text.trim());
                });
            }
        }
    }

    Timer {
        id: placementTimeout
        interval: root.placementTimeoutMs
        repeat: false
        running: false
        onTriggered: {
            if (!root.requestedPlacement) return;
            root.finishPlacement(placementDiagnostics.text.trim());
            if (placement.running) placement.running = false;
        }
    }

    Timer {
        id: clockTimer
        repeat: false
        running: false
        onTriggered: root.resync()
    }

    Component.onCompleted: root.scheduleTick()
    Component.onDestruction: placementTimeout.stop()
    onOpenedChanged: root.scheduleTick()
    onActiveFormatChanged: root.scheduleTick()

    // Small IPC surface for keyboard shortcuts and integration checks.
    ShellIpc {
        target: root.manageIpc ? (root.moduleName + ".calendar") : ""
        function status(): string { return JSON.stringify({opened:root.opened,editing:root.editing,year:root.viewYear,month:root.viewMonth,day:root.selectedDay,viewMode:root.viewMode,theme:root.selectedTheme,quote:root.quote,format:root.activeFormat,specialDays:root.showSpecial,holyDays:root.showHoly,quotes:root.showQuotes,placement:root.actualPlacement,placementState:root.placementState,placementError:root.placementError}) }
        function cycleFormat(): void { root.save("format", Model.nextFormat(root.activeFormat)) }
        function settings(): void { root.open(); root.editing = true }
        function nextMonth(): void { root.moveMonth(1) }
        function previousMonth(): void { root.moveMonth(-1) }
        function today(): void { root.goToToday() }
        function selectDay(day: int): void { root.selectDay(day) }
        function resync(): void { root.resync() }
    }

    WidgetButton {
        id: button
        anchors.fill: parent
        anchors.leftMargin: root.padLeft ? root.outerClockPadding : 0
        anchors.rightMargin: root.padRight ? root.outerClockPadding : 0
        bar: root.bar
        text: {
            if (root.vertical) return Model.time(root.now).slice(0, -3).replace(':', '\n');
            var core = Model.label(root.now, root.activeFormat, root.monthSystem, root.formatNum);
            if (!root.besideClock) return core;
            var sepLeft = Commons.I18n.rightToLeft ? root.clockSide === "centerBegin" : root.clockSide === "centerEnd";
            return (sepLeft ? "| " : "") + core + (sepLeft ? "" : " |");
        }
        // The regular clock already supplies padding beside the separator.
        horizontalMargin: root.besideClock ? 0 : 8.5
        labelVisible: true
        pressFeedbackButtons: Qt.NoButton
        tooltipText: Model.plain(strings.t("barHint"))
        onPressed: function(b) {
            if (b === Qt.RightButton) {
                root.resync();
                root.save("format", Model.nextFormat(root.activeFormat));
            } else {
                root.resync();
                root.toggle();
            }
        }
    }

    KeyboardPanel {
        id: panel
        anchorItem: button
        owner: root
        bar: root.bar
        open: root.opened
        centerOnBar: false
        focusTarget: panel.loadedContent
        contentWidth: panel.fittedContentWidth(Style.space(720))
        contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)
        content: FocusScope {
            implicitHeight: body.implicitHeight
            Keys.onPressed: function(event) {
                var key = Util.readingKey(event);
                if (event.key === Qt.Key_Escape) { if (root.editing) root.editing = false; else root.close(); }
                else if (!root.editing && key === Qt.Key_Left) root.moveMonth(-1);
                else if (!root.editing && key === Qt.Key_Right) root.moveMonth(1);
                else if (!root.editing && event.key === Qt.Key_Up) root.moveMonth(-10);
                else if (!root.editing && event.key === Qt.Key_Down) root.moveMonth(10);
                else if (!root.editing && (event.key === Qt.Key_Return || event.key === Qt.Key_Home)) root.goToToday();
                else return;
                event.accepted = true;
            }
            Flickable {
                anchors.fill: parent
                contentHeight: body.implicitHeight
                contentWidth: width
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: body
                    width: parent.width
                    spacing: Style.space(18)

                    Item {
                        width: parent.width; height: Style.space(32)
                        PlainText {
                            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                            text: strings.t(root.editing ? "settings" : "title").toUpperCase()
                            color: root.mutedFg
                            font.pixelSize: Style.font.caption
                            font.letterSpacing: 2
                        }
                        Row {
                            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                            spacing: Style.space(8)
                            Rectangle {
                                id: todayPill
                                visible: !root.editing && root.viewMode === "browsing"
                                width: todayPillLabel.implicitWidth + Style.space(18)
                                height: Style.space(26)
                                anchors.verticalCenter: parent.verticalCenter
                                radius: Style.cornerRadius > 0 ? height / 2 : 0
                                color: todayPillMouse.containsMouse || activeFocus
                                    ? Style.hoverFillFor(root.fg, Commons.Color.accent)
                                    : Qt.alpha(root.fg, 0.08)
                                border.width: Style.spacing.hairline
                                border.color: Qt.alpha(root.fg, 0.2)
                                activeFocusOnTab: true
                                Behavior on color { ColorAnimation { duration: Style.duration(60) } }
                                PlainText {
                                    id: todayPillLabel
                                    anchors.centerIn: parent
                                    text: strings.t("today")
                                    color: root.fg
                                    font.pixelSize: Style.font.caption
                                    font.bold: true
                                }
                                Keys.onReturnPressed: root.goToToday()
                                Keys.onSpacePressed: root.goToToday()
                                MouseArea {
                                    id: todayPillMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.goToToday()
                                }
                            }
                            PanelActionButton {
                                anchors.verticalCenter: parent.verticalCenter
                                iconText: root.editing ? "󰅖" : "󰒓"
                                tooltipText: Model.plain(strings.t(root.editing ? "back" : "settings"))
                                foreground: root.fg; fontFamily: root.family; focusable: true
                                onClicked: root.editing = !root.editing
                            }
                        }
                    }

                    Column {
                        visible: !root.editing
                        width: parent.width
                        spacing: Style.space(18)

                        Column {
                            width: parent.width
                            spacing: Style.space(4)
                            Item {
                                width: parent.width; height: hero.implicitHeight + Style.space(4)
                                PlainText {
                                    id: hero; anchors.horizontalCenter: parent.horizontalCenter
                                    text: Model.monthName(root.viewMonth, root.monthSystem) + " " + Commons.I18n.formatNumber(root.selectedDay)
                                    font.family: root.family; font.pixelSize: Math.min(Style.space(52), parent.width / 9); font.bold: true
                                    color: root.fg
                                }
                                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.goToToday() }
                            }
                            PlainText {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: root.selectedGregorianText
                                color: root.mutedFg
                                font.pixelSize: Style.font.bodySmall
                            }
                        }

                        Item {
                            width: parent.width; height: Style.space(22)
                            PlainText {
                                id: yearLabel; anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                                text: Commons.I18n.formatNumber(root.today.year)
                                color: root.mutedFg
                                font.pixelSize: Style.font.bodySmall
                            }
                            PlainText {
                                id: progressLabel; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                                text: Commons.I18n.formatNumber(Math.floor(Model.yearProgress(root.now) * 100)) + "%"
                                font.pixelSize: Style.font.bodySmall
                            }
                            Rectangle {
                                anchors.left: yearLabel.right; anchors.right: progressLabel.left; anchors.margins: Style.space(16); anchors.verticalCenter: parent.verticalCenter
                                height: Style.space(6); color: Qt.alpha(root.fg, 0.12); radius: Style.cornerRadius > 0 ? height / 2 : 0
                                Rectangle {
                                    width: parent.width * Model.yearProgress(root.now)
                                    height: parent.height; radius: parent.radius; color: root.fg
                                    Behavior on width { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
                                }
                            }
                        }

                        Item {
                            width: parent.width
                            implicitHeight: grid.implicitHeight
                            WheelHandler {
                                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                onWheel: function(event) {
                                    if (event.angleDelta.y > 0) root.moveMonth(-1);
                                    else if (event.angleDelta.y < 0) root.moveMonth(1);
                                }
                            }
                            Grid {
                                id: grid
                                width: parent.width
                                columns: root.viewMonth === 9 ? root.countDays : 10
                                rowSpacing: Style.space(4)
                                readonly property real cell: width / columns
                                Repeater {
                                    model: root.viewMonth === 9 ? root.countDays : 10
                                    PlainText {
                                        required property int index
                                        width: grid.cell; height: Style.space(28)
                                        text: root.viewMonth === 9 ? (index === 5 ? "+" : Commons.I18n.formatNumber(index + 1)) : Model.headings[index].toUpperCase()
                                        horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                                        font.pixelSize: Math.min(Style.font.caption, grid.cell / 5.1)
                                        color: root.mutedFg; font.bold: true
                                    }
                                }
                                Repeater {
                                    model: root.countDays
                                    Rectangle {
                                        id: cell
                                        required property int index
                                        readonly property int day: index + 1
                                        readonly property bool isToday: root.viewYear === root.today.year && root.viewMonth === root.today.monthIndex && day === root.today.day
                                        readonly property bool selected: root.selectedDay === day
                                        readonly property string theme: root.showSpecial ? Model.theme(root.viewMonth, day) : ""
                                        readonly property var holy: root.showHoly ? Model.holidays(root.viewMonth, day) : []
                                        width: grid.cell; height: Style.space(54)
                                        radius: Style.cornerRadius
                                        color: cellMouse.containsMouse || activeFocus
                                            ? Style.hoverFillFor(root.fg, Commons.Color.accent)
                                            : selected && !isToday ? Qt.alpha(root.fg, 0.08) : "transparent"
                                        border.width: isToday ? Style.spacing.hairline : 0
                                        border.color: Style.normalBorderFor(root.fg, Commons.Color.accent)
                                        activeFocusOnTab: true
                                        Keys.onReturnPressed: root.selectDay(day)
                                        Keys.onSpacePressed: root.selectDay(day)
                                        PlainText {
                                            anchors.centerIn: parent
                                            text: Commons.I18n.formatNumber(cell.day)
                                            color: root.fg; font.family: root.family; font.bold: cell.isToday
                                        }
                                        Row {
                                            anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: Style.space(7); spacing: Style.space(4)
                                            Rectangle {
                                                visible: cell.theme !== ""
                                                width: Style.space(12); height: Style.space(2)
                                                color: Model.themeColor(cell.theme, root.isDark)
                                                opacity: 0.85
                                            }
                                            Rectangle {
                                                visible: cell.holy.length > 0
                                                width: Style.space(4); height: width; radius: width / 2
                                                color: root.fg; opacity: 0.7
                                            }
                                        }
                                        MouseArea { id: cellMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.selectDay(cell.day) }
                                        PanelToolTip {
                                            visible: cellMouse.containsMouse && (cell.theme !== "" || cell.holy.length > 0)
                                            text: Model.plain(
                                                (cell.theme !== "" ? [strings.t(cell.theme)] : [])
                                                    .concat(cell.holy.map(function(v) { return strings.t(v); }))
                                                    .join(" · ")
                                            )
                                            fontFamily: root.family
                                        }
                                    }
                                }
                            }
                        }

                        Item {
                            width: parent.width; height: Style.space(34)
                            PlainText {
                                anchors.centerIn: parent
                                text: Model.monthName(root.viewMonth, root.monthSystem).toUpperCase() + " " + Commons.I18n.formatNumber(root.viewYear)
                                color: root.mutedFg
                                font.letterSpacing: 1
                                font.pixelSize: Style.font.bodySmall
                            }
                            PanelActionButton {
                                anchors.left: parent.left
                                iconText: Commons.I18n.rightToLeft ? "󰅂" : "󰅁"
                                foreground: root.fg
                                tooltipText: Model.plain(strings.t("previous"))
                                focusable: true
                                onClicked: root.moveMonth(-1)
                            }
                            PanelActionButton {
                                anchors.right: parent.right
                                iconText: Commons.I18n.rightToLeft ? "󰅁" : "󰅂"
                                foreground: root.fg
                                tooltipText: Model.plain(strings.t("next"))
                                focusable: true
                                onClicked: root.moveMonth(1)
                            }
                        }

                        PlainText {
                            visible: root.selectedHolidays.length > 0
                            width: parent.width; wrapMode: Text.WordWrap
                            text: root.selectedHolidays.map(function(v) { return strings.t(v); }).join(" · ")
                            color: Qt.alpha(root.fg, 0.78)
                            font.pixelSize: Style.font.bodySmall
                            horizontalAlignment: Text.AlignHCenter
                        }

                        Column {
                            visible: root.quote !== null
                            width: parent.width; spacing: Style.space(10)
                            Rectangle { width: parent.width; height: Style.spacing.hairline; color: Qt.alpha(root.fg, 0.12) }
                            PlainText {
                                width: parent.width
                                text: (root.selectedTheme !== "" ? strings.t(root.selectedTheme) : strings.t("dailyReflection")).toUpperCase()
                                font.pixelSize: Style.font.caption; font.letterSpacing: 2
                                color: root.selectedTheme !== "" ? Model.themeColor(root.selectedTheme, root.isDark) : root.fg
                                horizontalAlignment: Text.AlignHCenter
                            }
                            PlainText {
                                width: parent.width - Style.space(40); anchors.horizontalCenter: parent.horizontalCenter
                                wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter
                                text: root.quote ? '“' + root.quote.text + '”' : ''
                                font.pixelSize: Style.font.body; lineHeight: 1.3
                            }
                            PlainText {
                                width: parent.width
                                text: Model.quoteAttribution(root.quote)
                                color: root.mutedFg
                                font.pixelSize: Style.font.bodySmall
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }
                    }

                    Column {
                        visible: root.editing
                        width: parent.width; spacing: Style.space(8)
                        PlainText { text: strings.t("monthNames"); font.bold: true }
                        Repeater {
                            model: ["disciple", "numerical", "seasonal"]
                            SettingRow {
                                required property string modelData
                                width: parent.width
                                label: strings.t("months." + modelData)
                                checked: root.monthSystem === modelData
                                exclusive: true
                                onToggled: root.save("monthNames", modelData)
                            }
                        }
                        PlainText { text: strings.t("calendar"); font.bold: true }
                        SettingRow { width: parent.width; label: strings.t("special"); checked: root.showSpecial; onToggled: root.save("specialDays", !root.showSpecial) }
                        SettingRow { width: parent.width; label: strings.t("holy"); checked: root.showHoly; onToggled: root.save("holyDays", !root.showHoly) }
                        SettingRow { width: parent.width; label: strings.t("quotes"); checked: root.showQuotes; onToggled: root.save("quotes", !root.showQuotes) }
                        PlainText { text: strings.t("placement"); font.bold: true }
                        Repeater {
                            model: Model.placementChoices(root.liveLayout, root.moduleName)
                            SettingRow {
                                required property string modelData
                                width: parent.width
                                label: strings.t("place." + (!root.hasCenteredClock && (modelData === "centerBegin" || modelData === "centerEnd") ? modelData + ".section" : modelData))
                                checked: root.actualPlacement === modelData
                                exclusive: true
                                enabled: root.actualPlacement !== "" && root.placementState !== "moving" && !placement.running
                                onToggled: root.place(modelData)
                            }
                        }
                        PlainText {
                            width: parent.width; wrapMode: Text.WordWrap
                            visible: root.placementError !== ""
                            text: root.placementError
                            font.pixelSize: Style.font.bodySmall
                        }
                    }
                }
            }
        }
    }
}
