import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  required property var host
  required property var strings

  readonly property color foreground: Commons.Color.popups.text
  readonly property color dim: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.58)
  readonly property color divider: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.14)
  readonly property color surface: Commons.Color.popups.background
  readonly property color subtleFill: Style.selectedFillFor(foreground, Commons.Color.accent)
  readonly property color accent: Commons.Color.accent
  readonly property color urgent: Commons.Color.urgent

  implicitWidth: Style.space(340)
  implicitHeight: Style.space(430)
  readonly property bool composerFocused: composerInput.activeFocus

  function focusComposer() {
    composerInput.forceActiveFocus()
  }

  function submitDraft() {
    var trimmed = composerInput.text.trim()
    if (!trimmed || host.busy || host.providers.length === 0) return
    composerInput.text = ""
    host.sendMessage(trimmed)
  }

  ColumnLayout {
    anchors.fill: parent
    spacing: Style.space(10)

    // Header: icon + title + New Chat + Open in Terminal
    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(8)

      PlainText {
        text: "\u{F0068}"
        color: root.accent
        font.pixelSize: Math.round(Style.font.subtitle + 5)
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: 1

        PlainText {
          text: root.strings.t("title")
          color: root.foreground
          font.pixelSize: Style.font.subtitle
          font.bold: true
          elide: Text.ElideRight
          Layout.fillWidth: true
        }

        PlainText {
          text: root.strings.t("subtitle")
          color: root.dim
          font.pixelSize: Math.max(9, Style.font.body - 3)
          elide: Text.ElideRight
          Layout.fillWidth: true
        }
      }

      // New chat / clear button (only when the active chat has messages)
      Rectangle {
        id: newChatBtn
        visible: root.host.activeMessages.length > 0
        implicitWidth: Style.space(28)
        implicitHeight: Style.space(28)
        radius: Style.space(4)
        color: newChatMouse.containsMouse ? root.subtleFill : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.08)
        border.width: 1
        border.color: root.divider

        PlainText {
          anchors.centerIn: parent
          text: "↺"
          color: root.foreground
          font.pixelSize: Style.font.body + 2
          font.bold: true
        }

        MouseArea {
          id: newChatMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            root.host.newChat()
            root.focusComposer()
          }
        }
      }

      // Connect a new subscription (matches Agents panel + button)
      Rectangle {
        id: addSubBtn
        implicitWidth: Style.space(28)
        implicitHeight: Style.space(28)
        radius: Style.space(4)
        color: addSubMouse.containsMouse ? root.subtleFill : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.08)
        border.width: 1
        border.color: root.divider

        PlainText {
          anchors.centerIn: parent
          text: "+"
          color: root.foreground
          font.pixelSize: Style.font.body + 2
          font.bold: true
        }

        MouseArea {
          id: addSubMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.host.addSubscription()
        }
      }

      // Open in full terminal agent (~)
      Rectangle {
        id: handoffBtn
        implicitWidth: Style.space(28)
        implicitHeight: Style.space(28)
        radius: Style.space(4)
        color: handoffMouse.containsMouse ? root.subtleFill : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.08)
        border.width: 1
        border.color: root.divider
        opacity: root.host.providers.length > 0 ? 1.0 : 0.4

        PlainText {
          anchors.centerIn: parent
          text: ">_"
          color: root.foreground
          font.pixelSize: Math.max(10, Style.font.body - 1)
          font.bold: true
        }

        MouseArea {
          id: handoffMouse
          anchors.fill: parent
          hoverEnabled: true
          enabled: root.host.providers.length > 0
          cursorShape: Qt.PointingHandCursor
          onClicked: root.host.openInTerminal()
        }
      }
    }

    // Connected subscription selector pills
    Flow {
      Layout.fillWidth: true
      spacing: Style.space(6)
      visible: root.host.providers.length > 0

      Repeater {
        model: root.host.providers

        delegate: Rectangle {
          required property var modelData
          readonly property bool selected: modelData.id === root.host.selectedProviderId

          implicitHeight: Style.space(24)
          implicitWidth: pillRow.implicitWidth + Style.space(14)
          radius: Style.space(4)
          color: selected
            ? root.subtleFill
            : (pillMouse.containsMouse ? Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.1) : "transparent")
          border.width: 1
          border.color: selected ? root.accent : root.divider

          Row {
            id: pillRow
            anchors.centerIn: parent
            spacing: Style.space(4)

            PlainText {
              text: String(modelData.name || modelData.id)
              color: selected ? root.foreground : root.dim
              font.pixelSize: Math.max(10, Style.font.body - 1)
              font.bold: selected
            }

            PlainText {
              visible: String(modelData.tierLabel || "") !== ""
              text: "· " + String(modelData.tierLabel || "")
              color: root.dim
              font.pixelSize: Math.max(9, Style.font.body - 2)
            }
          }

          MouseArea {
            id: pillMouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: !root.host.busy
            cursorShape: root.host.busy ? Qt.ForbiddenCursor : Qt.PointingHandCursor
            onClicked: root.host.selectProvider(modelData.id)
          }
        }
      }
    }

    Rectangle {
      Layout.fillWidth: true
      implicitHeight: 1
      color: root.divider
    }

    // Chat messages / empty state
    Item {
      Layout.fillWidth: true
      Layout.fillHeight: true

      // Empty state (or no providers)
      ColumnLayout {
        anchors.centerIn: parent
        width: parent.width - Style.space(16)
        spacing: Style.space(6)
        visible: root.host.activeMessages.length === 0

        PlainText {
          Layout.fillWidth: true
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.Wrap
          text: root.host.providers.length === 0
            ? root.strings.t("noProvidersTitle")
            : root.strings.t("emptyTitle")
          color: root.foreground
          font.bold: true
        }

        PlainText {
          Layout.fillWidth: true
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.Wrap
          text: root.host.providers.length === 0
            ? root.strings.t("noProvidersHint")
            : root.strings.t("emptyHint")
          color: root.dim
          font.pixelSize: Math.max(10, Style.font.body - 1)
        }
      }

      ListView {
        id: messageList
        anchors.fill: parent
        clip: true
        spacing: Style.space(8)
        visible: root.host.activeMessages.length > 0
        model: root.host.activeMessages
        boundsBehavior: Flickable.StopAtBounds

        onCountChanged: Qt.callLater(function() { messageList.positionViewAtEnd() })
        onContentHeightChanged: Qt.callLater(function() { messageList.positionViewAtEnd() })

        delegate: Item {
          required property var modelData
          required property int index
          readonly property bool isUser: modelData.role === "user"
          readonly property bool isError: modelData.role === "error"
          readonly property string bodyText: {
            var raw = String(modelData.text || "")
            if (raw === "" && !isUser && root.host.busy && index === messageList.count - 1)
              return root.strings.t("thinking")
            return raw
          }

          width: messageList.width
          implicitHeight: bubble.implicitHeight

          Rectangle {
            id: bubble
            width: isUser
              ? Math.min(parent.width * 0.85, msgText.implicitWidth + Style.space(18))
              : parent.width
            anchors.right: isUser ? parent.right : undefined
            anchors.left: isUser ? undefined : parent.left
            implicitHeight: msgText.implicitHeight + Style.space(14)
            radius: Style.space(6)
            color: isUser
              ? root.subtleFill
              : (isError
                ? Qt.rgba(root.urgent.r, root.urgent.g, root.urgent.b, 0.16)
                : Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.05))
            border.width: isError ? 1 : 0
            border.color: isError ? root.urgent : "transparent"

            PlainText {
              id: msgText
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.margins: Style.space(8)
              wrapMode: Text.Wrap
              text: bodyText
              color: isError ? root.urgent : (bodyText === root.strings.t("thinking") ? root.dim : root.foreground)
              font.pixelSize: Style.font.body
            }
          }
        }
      }
    }

    Rectangle {
      Layout.fillWidth: true
      implicitHeight: 1
      color: root.divider
    }

    // Composer row
    RowLayout {
      Layout.fillWidth: true
      spacing: Style.space(6)

      Rectangle {
        Layout.fillWidth: true
        implicitHeight: Math.min(Style.space(88), Math.max(Style.space(34), composerInput.contentHeight + Style.space(14)))
        radius: Style.space(5)
        color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.07)
        border.width: 1
        border.color: composerInput.activeFocus ? root.accent : root.divider

        Flickable {
          id: composerFlick
          anchors.fill: parent
          anchors.margins: Style.space(7)
          clip: true
          contentWidth: width
          contentHeight: composerInput.contentHeight
          boundsBehavior: Flickable.StopAtBounds

          TextEdit {
            id: composerInput
            width: composerFlick.width
            color: root.foreground
            selectionColor: root.accent
            selectedTextColor: root.surface
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            wrapMode: TextEdit.Wrap
            enabled: root.host.providers.length > 0

            Keys.onReturnPressed: function(event) {
              if (event.modifiers & Qt.ShiftModifier) {
                event.accepted = false
              } else {
                event.accepted = true
                root.submitDraft()
              }
            }
            Keys.onEnterPressed: function(event) {
              if (event.modifiers & Qt.ShiftModifier) {
                event.accepted = false
              } else {
                event.accepted = true
                root.submitDraft()
              }
            }
            Keys.onEscapePressed: function(event) {
              event.accepted = true
              if (root.host.busy) root.host.stopStreaming()
              else root.host.close()
            }
          }

          PlainText {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: composerInput.text.length === 0
            text: root.strings.t("placeholder")
            color: root.dim
            elide: Text.ElideRight
          }
        }
      }

      Rectangle {
        id: sendBtn
        implicitWidth: Style.space(34)
        implicitHeight: Style.space(34)
        Layout.alignment: Qt.AlignBottom
        radius: Style.space(5)
        color: root.host.busy
          ? Qt.rgba(root.urgent.r, root.urgent.g, root.urgent.b, 0.22)
          : (sendMouse.containsMouse ? root.subtleFill : Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.22))
        border.width: 1
        border.color: root.host.busy ? root.urgent : root.accent
        opacity: (root.host.busy || (composerInput.text.trim().length > 0 && root.host.providers.length > 0)) ? 1.0 : 0.45

        PlainText {
          anchors.centerIn: parent
          text: root.host.busy ? "■" : "↵"
          color: root.host.busy ? root.urgent : root.foreground
          font.pixelSize: Style.font.body + 1
          font.bold: true
        }

        MouseArea {
          id: sendMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: {
            if (root.host.busy) root.host.stopStreaming()
            else root.submitDraft()
          }
        }
      }
    }
  }
}
