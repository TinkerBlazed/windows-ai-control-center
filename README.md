# Windows AI Control Center

A local Windows dashboard for ChatGPT, OpenCode, Hex, and FreeLLMAPI. It needs PowerShell 7 and Windows; it does not install a service, use admin rights during normal operation, listen on a port, or send telemetry.

## Run

Build the integrated Voice Switch component once, then launch from PowerShell 7 or your Windows Start menu. Quit AI Control Center from its tray menu before rebuilding:
~~~powershell
dotnet build VoiceSwitch/VoiceSwitch.csproj -c Release
pwsh -NoProfile -STA -File .\ControlCenter.ps1
~~~

- **Launch** uses the registered Windows Start entry.
- **Quit app / Restart app** request a polite close for a single verified window in the current session. Save first. Restart only requests launch once the matched processes exit. No force kill. If an app stays in the tray, the dashboard times out and asks you to use the app's own Quit.
- **Find installer** opens Microsoft Store search. Verify the publisher. Some apps are not listed; get those from their official vendor. This does not install or update anything.
- **MCP inventory** lists names from the supported per-user Codex and OpenCode configuration files. It does not show or upload commands, tokens, arguments, environment values, or server URLs. It neither runs servers nor verifies their health. It does not scan project configs or discover tools registered by plugins behind an app.
- **No verified process found** is not proof an app is stopped. Matching uses a Windows application ID or a verified Start-menu shortcut path, not a process name alone. Some installers, tray-only apps, or higher-privilege sessions may not expose a verifiable match.

## Checks

~~~powershell
pwsh -NoProfile -File .\ControlCenter.ps1 -SelfTest
pwsh -NoProfile -File .\ControlCenter.ps1 -InventoryOnly
dotnet build VoiceSwitch/VoiceSwitch.csproj -c Release
pwsh -NoProfile -STA -File .\ControlCenter.ps1 -UiSmoke
~~~

The smoke check builds and exercises all five views without opening or closing managed apps. Verify each app separately with no active work before relying on real restart. Next: verify the live process identity adapters, add vetted publisher/package links and explicit install previews, then add opt-in local history. A future browser preview should be read-only unless a separate authenticated local companion is designed.

## Preview 2: overview, installed, discover, and MCP

- **Overview** shows a searchable curated directory with installation evidence and verified runtime kept separate.
- **Installed** uses Start entries or exact-name Windows uninstall records. A Start listing is evidence of installation, not always a safe launch target. Unknown versions and unverified processes are shown as such.
- **Discover** lists the four original tools plus Ollama and LM Studio, with official vendor pages where verified and Store search as a fallback. No installer runs from this dashboard.
- **MCP inventory** remains read-only. Names are not sent to GitHub.
- Restart also waits on process IDs verified before the close request. If identity stops being readable while a prior PID exists, the app waits instead of assuming the process exited.

UI references: [UniGetUI](https://github.com/Devolutions/UniGetUI) for distinct package views, [Wintoys creator's WinUI 3 announcement](https://www.linkedin.com/posts/bogdan-patraucean_microsoft-dotnet-windows-activity-7056215595440123904-abFJ) and [Windows navigation guidance](https://learn.microsoft.com/en-us/windows/apps/design/controls/navigationview) for the navigation rail. This preview remains WinForms and does not require the Windows App SDK.

Use the same launch command above. Close the older preview window if it is still open. The initial controls still only operate on a verified target. '-RuntimeAudit' prints summary counts without launching apps or inspecting MCP configuration.

## Preview 2.1: Windows appearance

The dashboard follows the Windows **app** light/dark setting (not the taskbar theme) and periodically checks for changes while open. High contrast uses Windows system colors. Windows-owned dialogs and controls may render according to their own behavior. No Windows setting is changed.

## Preview 3.1: visual hierarchy

Overview summary cards draw from the current catalog and verified process state. A searchable, less dense list and a selected-tool panel keep the next action close. Launch/quit/restart are confined to Overview and Installed; vendor and Store links are confined to Discover. Ctrl+F focuses search. Dark and contrast behavior still tracks Windows.

Visual references: [Devolutions UniGetUI screenshots](https://devolutions.net/unigetui/), [UniGetUI Store gallery](https://apps.microsoft.com/detail/xpfftq032ptphf), and [Wintoys Store gallery](https://apps.microsoft.com/detail/9p8ltpgcnrp1). The implementation is still WinForms; the visual patterns are adapted, not a WinUI port.

## Voice Switch (ChatGPT + Discord)

Open **Voice Switch** in the main dashboard navigation. It is integrated into the same process; no secondary app window is needed. Build once:

~~~powershell
dotnet build VoiceSwitch/VoiceSwitch.csproj -c Release
~~~

Default keyboard chords: Ctrl+Alt+F9 swaps the exclusive active mic; Ctrl+Alt+F10 temporarily switches to the other conversation while held and restores the previous pair on release. When neither or both are unmuted, swap selects the last preferred exclusive destination (initially ChatGPT); hold chooses its alternate. Both apps retain their normal manual mute controls. Disable shortcuts to configure each chord independently: Ctrl, Shift, Alt and Win modifiers, letters, numbers, F1-F24, numpad and common navigation/punctuation keys. Bare function keys are allowed, but typing keys require a modifier. Enable to validate and persist; duplicate/global conflicts are rejected, and Ctrl+Alt+F11 remains reserved for the existing audio scene shortcut. Other F11 combinations are allowed when Windows accepts them. Local app-specific shortcuts may still conflict; choose unused chords. Reset defaults returns to Ctrl+Alt+F9/F10. The program registers global Windows shortcuts while enabled and running. Minimize or close the dashboard to keep the shortcuts active in the notification area. Open the dashboard using the tray icon or Start menu; choose Quit AI Control Center in the tray menu (or sidebar) to release the shortcuts and exit. Disabling shortcuts is remembered. Preferences save locally; no service, automatic startup entry, audio driver or network credential.

Voice Switch uses Windows UI Automation to read and toggle only verified ChatGPT and Discord desktop microphone controls. It never toggles the system microphone or deafen, captures audio, or sends keystrokes into a chat. It mutes before unmuting and checks each change, aborts if either target disappears or control state is ambiguous, and refuses Discord deafen. Its Discord adapter uses the verified toggle state because Discord may retain the accessible name Mute when muted. Restore is conditional on the same controls and expected temporary state; manual changes are respected. Both apps need an accessible call window. No guarantee if an app is minimized, window changed, or its UI is redesigned. Confirm the visual mute indicators before private speech; if a transition fails, use the apps' own mute controls. No assumed mute state or repeated blind toggle.

Checks: build, VoiceSwitch.exe --self-test (synthetic routing), VoiceSwitch.exe --inspect (read-only live state), and dashboard -UiSmoke. A live user-initiated shortcut test is required before relying on the shortcuts in a call.

## Preview 4: integrated Voice Switch and notification area

- Five main-window views, a wider navigation rail, clearer action labels, more spacious cards and an app icon. The native window follows Windows theme; rounded system corners are requested where supported.
- Voice Switch uses a message-only hotkey window independent of dashboard visibility. Minimize and window-close hide the taskbar window without ending the process. The notification-area menu exposes Open, Voice Switch, and Quit. Windows may place the icon inside its hidden-icon overflow.
- A second launch restores the existing dashboard instead of starting another keyboard registration. The previous standalone switcher should be quit before enabling the integrated one. Normal startup honors the saved enabled setting and never changes either mic just by launching.
- The `-UiSmoke -NativeHotkeySmoke` test exercises a real Windows message loop and hotkey registration, with fake microphones. It verifies routing-message delivery while minimized, close-to-tray, restore and explicit quit. It never toggles a live microphone. Real-call validation remains separate.
- Local Start menu entry is a user-level shortcut to the current checkout; a distributable installer remains a future release goal.

## Development status

Private developer preview. Before a public release: verify live mute and hold/release transitions in more call states, ensure supported installed app variants are detected without personal assumptions, make conflict handling and any reserved shortcuts user-configurable, add a distributable build and clear uninstall instructions, and document accessibility limitations. No release artifact or public listing is published by this checkpoint.
