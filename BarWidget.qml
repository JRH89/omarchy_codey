import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "jrh89.codey"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property string pluginDir: {
    var url = String(Qt.resolvedUrl("."))
    if (url.indexOf("file://") === 0) url = url.slice(7)
    return url.replace(/\/+$/, "")
  }
  readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")
  readonly property string statePath: stateHome + "/omarchy/codey-chat.json"

  property bool popupOpen: false
  readonly property bool opened: popupOpen
  property var providers: []
  property string selectedProviderId: ""
  property var sessions: ({})
  property bool busy: false
  property bool providersLoaded: false

  readonly property var activeMessages: {
    var entry = sessions && selectedProviderId ? sessions[selectedProviderId] : null
    return entry && Array.isArray(entry.messages) ? entry.messages : []
  }

  Commons.Translations {
    id: i18nStrings
    directory: Qt.resolvedUrl("i18n")
  }

  function open() {
    if (popupOpen) return
    if (bar && typeof bar.registerPopout === "function")
      bar.registerPopout(root)
    popupOpen = true
    if (!providersLoaded) refreshProviders()
    Qt.callLater(function() {
      if (panel.loadedContent && panel.loadedContent.chatPanel)
        panel.loadedContent.chatPanel.focusComposer()
    })
  }

  function close() {
    if (!popupOpen) return
    popupOpen = false
    if (bar && typeof bar.unregisterPopout === "function")
      bar.unregisterPopout(root)
  }

  function toggle() {
    if (popupOpen) close()
    else open()
  }

  function refreshProviders() {
    if (providersProcess.running) return
    providersBuffer = ""
    providersProcess.running = true
  }

  function selectProvider(providerId) {
    if (busy || !providerId || providerId === selectedProviderId) return
    selectedProviderId = String(providerId)
    saveState()
  }

  function ensureSession(providerId) {
    var copy = Object.assign({}, sessions || {})
    if (!copy[providerId] || typeof copy[providerId] !== "object")
      copy[providerId] = { sessionId: "", messages: [] }
    if (!Array.isArray(copy[providerId].messages))
      copy[providerId].messages = []
    return copy
  }

  function appendMessage(providerId, role, text) {
    var copy = ensureSession(providerId)
    var msgs = copy[providerId].messages.slice(-39)
    if (role === "error" && msgs.length > 0 && msgs[msgs.length - 1].role === "assistant" && String(msgs[msgs.length - 1].text || "") === "") {
      msgs[msgs.length - 1] = { role: "error", text: String(text || "") }
    } else {
      msgs.push({ role: role, text: String(text || "") })
    }
    copy[providerId] = {
      sessionId: String(copy[providerId].sessionId || ""),
      messages: msgs
    }
    sessions = copy
  }

  function appendDelta(providerId, deltaText) {
    if (!deltaText) return
    var copy = ensureSession(providerId)
    var msgs = copy[providerId].messages.slice()
    if (msgs.length === 0 || msgs[msgs.length - 1].role !== "assistant") {
      msgs.push({ role: "assistant", text: String(deltaText) })
    } else {
      var last = msgs[msgs.length - 1]
      msgs[msgs.length - 1] = { role: "assistant", text: String(last.text || "") + String(deltaText) }
    }
    copy[providerId] = {
      sessionId: String(copy[providerId].sessionId || ""),
      messages: msgs
    }
    sessions = copy
  }

  function setSessionId(providerId, sessionId) {
    if (!sessionId) return
    var copy = ensureSession(providerId)
    copy[providerId] = {
      sessionId: String(sessionId),
      messages: copy[providerId].messages.slice()
    }
    sessions = copy
  }

  function sendMessage(promptText) {
    if (busy || !selectedProviderId || !promptText) return
    var pid = selectedProviderId
    var existing = sessions && sessions[pid] ? String(sessions[pid].sessionId || "") : ""
    appendMessage(pid, "user", promptText)
    appendMessage(pid, "assistant", "")
    saveState()

    chatProcess.activeProviderId = pid
    chatProcess.command = [
      "python3",
      root.pluginDir + "/bin/codey-chat.py",
      "chat",
      "--provider", pid,
      "--session", existing,
      "--prompt", promptText
    ]
    busy = true
    chatProcess.running = true
  }

  function stopStreaming() {
    if (chatProcess.running) chatProcess.running = false
    busy = false
  }

  function addSubscription() {
    providersLoaded = false
    Quickshell.execDetached([
      "omarchy-launch-floating-terminal-with-presentation",
      "omarchy-agent-account-add"
    ])
    close()
  }

  function newChat() {
    stopStreaming()
    if (!selectedProviderId) return
    var copy = ensureSession(selectedProviderId)
    copy[selectedProviderId] = { sessionId: "", messages: [] }
    sessions = copy
    saveState()
  }

  function buildHandoffContext() {
    var msgs = activeMessages
    if (!msgs || msgs.length === 0) return ""
    var slice = msgs.slice(-6)
    var lines = ["Continue helping me customize my Omarchy setup based on this brief chat:"]
    for (var i = 0; i < slice.length; i++) {
      var role = slice[i].role === "user" ? "User" : "Assistant"
      lines.push(role + ": " + String(slice[i].text || "").slice(0, 600))
    }
    return lines.join("\n")
  }

  function openInTerminal() {
    if (!selectedProviderId) return
    var sid = sessions && sessions[selectedProviderId]
      ? String(sessions[selectedProviderId].sessionId || "")
      : ""
    var context = sid ? "" : buildHandoffContext()
    Quickshell.execDetached([
      root.pluginDir + "/bin/codey-handoff.sh",
      selectedProviderId,
      sid,
      context
    ])
    close()
  }

  function loadState(raw) {
    var text = String(raw || "").trim()
    if (!text) return
    try {
      var parsed = JSON.parse(text)
      if (!parsed || typeof parsed !== "object") return
      if (typeof parsed.selectedProviderId === "string" && parsed.selectedProviderId)
        selectedProviderId = parsed.selectedProviderId
      if (parsed.sessions && typeof parsed.sessions === "object")
        sessions = parsed.sessions
    } catch (e) {
      // Ignore corrupt state and start fresh.
    }
  }

  function saveState() {
    var payload = {
      selectedProviderId: selectedProviderId,
      sessions: sessions || ({})
    }
    stateFile.setText(JSON.stringify(payload, null, 2) + "\n")
  }

  FileView {
    id: stateFile
    path: root.statePath
    atomicWrites: true
    printErrors: false
    onLoaded: root.loadState(text())
  }

  property string providersBuffer: ""

  Process {
    id: providersProcess
    command: ["python3", root.pluginDir + "/bin/codey-chat.py", "providers"]
    stdout: SplitParser {
      onRead: function(line) { root.providersBuffer += line + "\n" }
    }
    onExited: function(exitCode) {
      root.providersLoaded = true
      if (exitCode !== 0) return
      try {
        var list = JSON.parse(root.providersBuffer.trim() || "[]")
        if (!Array.isArray(list)) return
        root.providers = list
        var found = false
        for (var i = 0; i < list.length; i++) {
          if (list[i].id === root.selectedProviderId) {
            found = true
            break
          }
        }
        if (!found && list.length > 0)
          root.selectedProviderId = String(list[0].id)
      } catch (e) {
        // Ignore malformed discovery output.
      }
    }
  }

  Process {
    id: chatProcess
    property string activeProviderId: ""

    stdout: SplitParser {
      onRead: function(line) {
        var trimmed = String(line || "").trim()
        if (!trimmed) return
        try {
          var ev = JSON.parse(trimmed)
          if (!ev || typeof ev !== "object") return
          var pid = chatProcess.activeProviderId
          if (ev.type === "session" && ev.id) {
            root.setSessionId(pid, String(ev.id))
          } else if (ev.type === "delta" && ev.text) {
            root.appendDelta(pid, String(ev.text))
          } else if (ev.type === "error" && ev.message) {
            root.appendMessage(pid, "error", i18nStrings.t("errorPrefix").arg(String(ev.message)))
          }
        } catch (e) {
          // Ignore non-JSON lines.
        }
      }
    }

    onExited: function() {
      root.busy = false
      root.saveState()
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{F0068}"
    active: root.popupOpen
    activeColor: Commons.Color.accent
    tooltipText: i18nStrings.t("tooltip")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: panel.fittedContentWidth(Style.space(340))
    contentHeight: panel.fittedContentHeight(Style.space(430))

    content: PanelKeyCatcher {
      property alias chatPanel: chatView
      blocked: chatView.composerFocused
      onCloseRequested: root.close()

      ChatPanel {
        id: chatView
        anchors.fill: parent
        host: root
        strings: i18nStrings
      }
    }
  }
}
