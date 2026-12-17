// Quickshell — Central de Controle lateral (quick settings)
//
// Painel que desliza da direita com rede cabeada, Tailscale, Wi-Fi e
// Bluetooth. Wi-Fi e Bluetooth só aparecem quando existe hardware
// correspondente (o helper ~/.local/bin/qs-control-net informa isso em
// "available"). A rede cabeada aparece sempre.
//
// Abrir/fechar: qs ipc call panel toggle   (ver qs-control-center-toggle)
// Roda com: qs -c control-center

import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import QtQuick

ShellRoot {
    id: root

    // ------------------------------------------------------------- estado
    readonly property string helper: "/home/lambertini/.local/bin/qs-control-net"

    property var data: ({})
    property bool busy: false
    property string message: ""
    property string selectedSsid: ""
    property var scanResults: []
    property bool opened: false
    property bool instant: false

    readonly property var ethernet: root.data.ethernet || []
    readonly property var wifi: root.data.wifi || ({})
    readonly property var bluetooth: root.data.bluetooth || ({})
    readonly property var tailscale: root.data.tailscale || ({})

    readonly property var targetScreen: {
        const fm = Hyprland.focusedMonitor
        if (fm) {
            for (const s of Quickshell.screens)
                if (s.name === fm.name) return s
        }
        return Quickshell.screens.length > 0 ? Quickshell.screens[0] : null
    }

    function toggle(): void {
        if (root.opened) root.close()
        else root.open()
    }

    function toggleInstant(): void {
        if (root.opened) root.close(true)
        else root.open(true)
    }

    function open(instantly) {
        root.instant = instantly === true
        root.opened = true
        root.refresh()
    }

    function close(instantly) {
        root.instant = instantly === true
        root.opened = false
        root.selectedSsid = ""
        root.scanResults = []
        root.message = ""
    }

    function refresh(): void {
        if (statusProc.running) return
        statusProc.running = true
    }

    function applyStatus(text) {
        try {
            const parsed = JSON.parse(text)
            if (parsed.ok === false) {
                root.message = parsed.error || "erro ao consultar o sistema"
                return
            }
            root.data = parsed
        } catch (e) {
            root.message = "resposta inválida do helper"
        }
    }

    function runAction(args) {
        if (root.busy) return
        root.busy = true
        root.message = ""
        actProc.command = [root.helper].concat(args)
        actProc.running = true
    }

    // ------------------------------------------------------------- dados
    Process {
        id: statusProc
        command: [root.helper, "status"]
        stdout: StdioCollector {
            onStreamFinished: root.applyStatus(this.text)
        }
    }

    Process {
        id: actProc
        stdout: StdioCollector {
            onStreamFinished: {
                const text = this.text
                root.busy = false
                try {
                    const result = JSON.parse(text)
                    if (Array.isArray(result.devices)) {
                        root.scanResults = result.devices
                        root.message = result.ok
                            ? (result.devices.length === 0 ? "Nenhum dispositivo novo encontrado" : "")
                            : (result.error || "falha no escaneamento")
                    } else if (!result.ok) {
                        root.message = (result.output || result.error || "falha na operação")
                    } else {
                        root.message = ""
                        root.selectedSsid = ""
                        root.scanResults = []
                    }
                } catch (e) {
                    root.message = "resposta inválida do helper"
                }
                root.refresh()
            }
        }
    }

    Timer {
        interval: 4000
        repeat: true
        running: root.opened
        onTriggered: root.refresh()
    }

    // ------------------------------------------------------------- painel
    PanelWindow {
        id: panel

        screen: root.targetScreen
        color: "transparent"
        implicitWidth: 384
        exclusiveZone: -1
        focusable: true

        anchors {
            top: true
            bottom: true
            right: true
        }

        // desliza: slide 0 = fora da tela, 1 = encostado na borda direita
        property bool realized: false
        property real slide: 0

        margins {
            top: 8
            bottom: 8
            right: 8 - (1 - slide) * panel.implicitWidth
        }

        visible: realized

        Behavior on slide {
            enabled: !root.instant

            NumberAnimation {
                duration: 200
                easing.type: Easing.OutCubic
            }
        }

        onSlideChanged: {
            if (slide === 0) panel.realized = false
        }

        WlrLayershell.namespace: "qs-control-center"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

        Connections {
            target: root

            function onOpenedChanged() {
                if (root.opened) {
                    panel.realized = true
                    panel.slide = 1
                } else {
                    panel.slide = 0
                }
                root.instant = false
            }
        }

        Shortcut {
            sequence: "Escape"
            onActivated: root.close()
        }

        // fundo
        Rectangle {
            anchors.fill: parent
            radius: 16
            color: "#f51e1e2e"
            border.width: 1
            border.color: "#1fffffff"

            Flickable {
                id: flick
                anchors.fill: parent
                anchors.margins: 16
                clip: true
                contentWidth: width
                contentHeight: col.implicitHeight
                boundsBehavior: Flickable.StopAtBounds

                Column {
                    id: col
                    width: flick.width
                    spacing: 14

                    // ---------------------------------------- cabeçalho
                    Item {
                        width: col.width
                        height: 26

                        Text {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Central de Controle"
                            color: "#e8e8ec"
                            font.pixelSize: 15
                            font.bold: true
                        }

                        Item {
                            id: closeButton
                            width: 26
                            height: 26
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter

                            Rectangle {
                                anchors.fill: parent
                                radius: 13
                                color: closeMouse.containsMouse ? "#1affffff" : "transparent"
                            }

                            Text {
                                anchors.centerIn: parent
                                text: "✕"
                                color: "#b9b9c2"
                                font.pixelSize: 13
                            }

                            MouseArea {
                                id: closeMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.close()
                            }
                        }
                    }

                    // ---------------------------------------- rede cabeada
                    Column {
                        width: col.width
                        spacing: 6

                        SectionLabel {
                            text: "REDE CABEADA"
                        }

                        Repeater {
                            model: root.ethernet

                            Item {
                                required property var modelData
                                width: col.width
                                height: ethColumn.implicitHeight + 4

                                Column {
                                    id: ethColumn
                                    anchors.left: parent.left
                                    anchors.right: ethPill.left
                                    anchors.rightMargin: 10
                                    spacing: 2

                                    Text {
                                        text: modelData.connection || modelData.device
                                        color: "#e0e0e6"
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                        width: parent.width
                                        textFormat: Text.PlainText
                                    }

                                    Text {
                                        text: modelData.connected
                                            ? (modelData.ip || "conectada") + (modelData.gateway ? "  ·  gw " + modelData.gateway : "")
                                            : "desconectada (" + modelData.device + ")"
                                        color: modelData.connected ? "#7ad17a" : "#8a8a94"
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                        width: parent.width
                                        textFormat: Text.PlainText
                                    }
                                }

                                Pill {
                                    id: ethPill
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    label: modelData.connected ? "Desconectar" : "Conectar"
                                    usable: !root.busy
                                    onClicked: root.runAction([
                                        modelData.connected ? "eth-disconnect" : "eth-connect",
                                        modelData.device
                                    ])
                                }
                            }
                        }

                        Text {
                            visible: root.ethernet.length === 0
                            text: "Nenhuma interface cabeada"
                            color: "#8a8a94"
                            font.pixelSize: 11
                        }
                    }

                    Separator {}

                    // ---------------------------------------- tailscale
                    Column {
                        width: col.width
                        spacing: 6
                        visible: root.tailscale.installed === true

                        SectionLabel {
                            text: "TAILSCALE"
                        }

                        Item {
                            width: col.width
                            height: 28

                            Rectangle {
                                id: tsDot
                                width: 8
                                height: 8
                                radius: 4
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                color: root.tailscale.up ? "#7ad17a" : "#6b6b78"
                            }

                            Text {
                                anchors.left: tsDot.right
                                anchors.leftMargin: 8
                                anchors.right: tsPill.left
                                anchors.rightMargin: 10
                                anchors.verticalCenter: parent.verticalCenter
                                elide: Text.ElideRight
                                color: "#c9c9d2"
                                font.pixelSize: 11
                                textFormat: Text.PlainText
                                text: (root.tailscale.up ? "ativa" : "desligada")
                                    + (root.tailscale.ip ? "  ·  " + root.tailscale.ip : "")
                                    + (root.tailscale.self ? "  (" + root.tailscale.self + ")" : "")
                            }

                            Pill {
                                id: tsPill
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                label: root.tailscale.up ? "Desligar" : "Ligar"
                                usable: !root.busy
                                onClicked: root.runAction([root.tailscale.up ? "ts-down" : "ts-up"])
                            }
                        }
                    }

                    // ---------------------------------------- wi-fi
                    Column {
                        width: col.width
                        spacing: 6
                        visible: root.wifi.available === true

                        Separator {}

                        Item {
                            width: col.width
                            height: 24

                            SectionLabel {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: "WI-FI"
                            }

                            Switch {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                checked: root.wifi.enabled === true
                                onToggled: root.runAction([root.wifi.enabled ? "wifi-off" : "wifi-on"])
                            }
                        }

                        Column {
                            width: col.width
                            spacing: 2
                            visible: root.wifi.enabled === true

                            Repeater {
                                model: (root.wifi.networks || []).slice(0, 8)

                                Item {
                                    required property var modelData
                                    width: col.width
                                    height: 34

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: 8
                                        color: root.selectedSsid === modelData.ssid
                                            ? "#1affffff"
                                            : (netMouse.containsMouse ? "#0dffffff" : "transparent")
                                    }

                                    Text {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 8
                                        anchors.right: signalText.left
                                        anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        elide: Text.ElideRight
                                        color: modelData.active ? "#df6124" : "#dcdce2"
                                        font.pixelSize: 12
                                        textFormat: Text.PlainText
                                        text: (modelData.active ? "● " : "") + modelData.ssid
                                    }

                                    Text {
                                        id: signalText
                                        anchors.right: parent.right
                                        anchors.rightMargin: 8
                                        anchors.verticalCenter: parent.verticalCenter
                                        color: "#8a8a94"
                                        font.pixelSize: 10
                                        text: (modelData.security ? "🔒 " : "") + modelData.strength + "%"
                                    }

                                    MouseArea {
                                        id: netMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.message = ""
                                            root.selectedSsid = (root.selectedSsid === modelData.ssid) ? "" : modelData.ssid
                                        }
                                    }
                                }
                            }

                            Text {
                                visible: (root.wifi.networks || []).length === 0
                                text: "Nenhuma rede encontrada"
                                color: "#8a8a94"
                                font.pixelSize: 11
                            }
                        }

                        // senha da rede selecionada
                        Column {
                            width: col.width
                            spacing: 6
                            visible: root.selectedSsid !== ""

                            Item {
                                width: col.width
                                height: 32

                                Rectangle {
                                    anchors.fill: parent
                                    radius: 8
                                    color: "#40000000"
                                    border.width: 1
                                    border.color: passwordInput.activeFocus ? "#df6124" : "#26ffffff"

                                    TextInput {
                                        id: passwordInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        verticalAlignment: TextInput.AlignVCenter
                                        color: "#e6e6ea"
                                        font.pixelSize: 12
                                        echoMode: TextInput.Password
                                        selectByMouse: true
                                        clip: true
                                        onAccepted: root.runAction(["wifi-connect", root.selectedSsid, text])
                                    }

                                    Text {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: passwordInput.text === ""
                                        text: "Senha de " + root.selectedSsid
                                        color: "#7c7c88"
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                        width: parent.width - 20
                                        textFormat: Text.PlainText
                                    }
                                }
                            }

                            Pill {
                                label: root.busy ? "Conectando…" : "Conectar"
                                accent: true
                                usable: !root.busy
                                onClicked: root.runAction(["wifi-connect", root.selectedSsid, passwordInput.text])
                            }
                        }
                    }

                    // ---------------------------------------- bluetooth
                    Column {
                        width: col.width
                        spacing: 6
                        visible: root.bluetooth.available === true

                        Separator {}

                        Item {
                            width: col.width
                            height: 24

                            SectionLabel {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                text: "BLUETOOTH"
                            }

                            Row {
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 8

                                Pill {
                                    visible: root.bluetooth.enabled === true
                                    label: root.busy ? "Escaneando…" : "Escanear"
                                    usable: !root.busy
                                    onClicked: {
                                        root.scanResults = []
                                        root.runAction(["bt-scan", "10"])
                                    }
                                }

                                Switch {
                                    anchors.verticalCenter: parent.verticalCenter
                                    checked: root.bluetooth.enabled === true
                                    onToggled: root.runAction([root.bluetooth.enabled ? "bt-off" : "bt-on"])
                                }
                            }
                        }

                        Repeater {
                            model: root.bluetooth.enabled === true ? (root.bluetooth.devices || []) : []

                            Item {
                                required property var modelData
                                width: col.width
                                height: 34

                                Column {
                                    anchors.left: parent.left
                                    anchors.right: btPill.left
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 1

                                    Text {
                                        text: modelData.name
                                        color: modelData.connected ? "#df6124" : "#dcdce2"
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                        width: parent.width
                                        textFormat: Text.PlainText
                                    }

                                    Text {
                                        text: modelData.mac + (modelData.connected ? "  ·  conectado" : "  ·  pareado")
                                        color: "#8a8a94"
                                        font.pixelSize: 9
                                    }
                                }

                                Pill {
                                    id: btPill
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    label: modelData.connected ? "Desconectar" : "Conectar"
                                    usable: !root.busy
                                    onClicked: root.runAction([
                                        modelData.connected ? "bt-disconnect" : "bt-connect",
                                        modelData.mac
                                    ])
                                }
                            }
                        }

                        Text {
                            visible: root.bluetooth.enabled === true && (root.bluetooth.devices || []).length === 0
                            text: "Nenhum dispositivo pareado"
                            color: "#8a8a94"
                            font.pixelSize: 11
                        }

                        Text {
                            visible: root.bluetooth.enabled === true && root.scanResults.length > 0
                            text: "Dispositivos encontrados (não pareados)"
                            color: "#8a8a94"
                            font.pixelSize: 9
                        }

                        Repeater {
                            model: root.bluetooth.enabled === true ? root.scanResults : []

                            Item {
                                required property var modelData
                                width: col.width
                                height: 34

                                Column {
                                    anchors.left: parent.left
                                    anchors.right: scanPill.left
                                    anchors.rightMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 1

                                    Text {
                                        text: modelData.name
                                        color: "#dcdce2"
                                        font.pixelSize: 12
                                        elide: Text.ElideRight
                                        width: parent.width
                                        textFormat: Text.PlainText
                                    }

                                    Text {
                                        text: modelData.mac + "  ·  encontrado"
                                        color: "#8a8a94"
                                        font.pixelSize: 9
                                    }
                                }

                                Pill {
                                    id: scanPill
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    label: "Parear"
                                    accent: true
                                    usable: !root.busy
                                    onClicked: root.runAction(["bt-pair", modelData.mac])
                                }
                            }
                        }
                    }

                    // ---------------------------------------- rodapé
                    Separator {}

                    Item {
                        width: col.width
                        height: 30

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            Pill {
                                label: "Mais opções"
                                onClicked: Quickshell.execDetached([
                                    "/home/lambertini/.config/hypr/scripts/control-center.sh"
                                ])
                            }

                            Pill {
                                label: "Config. de rede"
                                onClicked: Quickshell.execDetached(["nm-connection-editor"])
                            }
                        }
                    }

                    Text {
                        width: col.width
                        visible: root.message !== ""
                        text: root.message
                        color: "#ff8a7a"
                        font.pixelSize: 10
                        wrapMode: Text.WordWrap
                        textFormat: Text.PlainText
                    }

                    Text {
                        width: col.width
                        text: "Esc fecha  ·  clique de novo no ícone para fechar"
                        color: "#6b6b78"
                        font.pixelSize: 9
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------- IPC
    IpcHandler {
        target: "panel"

        function toggle(): void {
            root.toggle()
        }

        function toggleInstant(): void {
            root.toggleInstant()
        }

        function reveal(): void {
            root.open()
        }

        function revealInstant(): void {
            root.open(true)
        }

        function dismiss(): void {
            root.close()
        }

        function visible(): bool {
            return root.opened
        }

        function state(): string {
            return JSON.stringify({
                opened: root.opened,
                realized: panel.realized,
                slide: panel.slide,
                visible: panel.visible,
                screen: panel.screen ? panel.screen.name : null,
                target: root.targetScreen ? root.targetScreen.name : null,
                screens: Quickshell.screens.map(s => s.name),
                focused: root.data ? "ok" : "no"
            })
        }
    }

    // ------------------------------------------------------------- partes
    component SectionLabel: Text {
        color: "#8a8a94"
        font.pixelSize: 9
        font.bold: true
        font.letterSpacing: 1.2
    }

    component Separator: Rectangle {
        width: col.width
        height: 1
        color: "#14ffffff"
    }

    component Pill: Rectangle {
        id: pill

        property string label: ""
        property bool accent: false
        property bool usable: true

        signal clicked()

        implicitWidth: pillText.implicitWidth + 22
        implicitHeight: 24
        radius: 12
        opacity: pill.usable ? 1 : 0.45

        color: pill.accent
            ? (pillMouse.containsMouse ? "#ef7030" : "#df6124")
            : (pillMouse.containsMouse ? "#3c3c4c" : "#2e2e3c")

        Text {
            id: pillText
            anchors.centerIn: parent
            text: pill.label
            color: pill.accent ? "#ffffff" : "#cfcfd8"
            font.pixelSize: 10
            font.bold: true
        }

        MouseArea {
            id: pillMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            enabled: pill.usable
            onClicked: pill.clicked()
        }
    }

    component Switch: Rectangle {
        id: sw

        property bool checked: false

        signal toggled()

        implicitWidth: 38
        implicitHeight: 20
        radius: 10
        color: sw.checked ? "#df6124" : "#3a3a48"

        Behavior on color {
            ColorAnimation {
                duration: 120
            }
        }

        Rectangle {
            width: 16
            height: 16
            radius: 8
            y: 2
            color: "#ffffff"
            x: sw.checked ? sw.width - 18 : 2

            Behavior on x {
                NumberAnimation {
                    duration: 120
                    easing.type: Easing.OutCubic
                }
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: sw.toggled()
        }
    }
}
