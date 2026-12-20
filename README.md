# Windows AI Control Center

A local Windows dashboard for ChatGPT, OpenCode, Hex, and FreeLLMAPI. It needs PowerShell 7 and Windows; it does not install a service, use admin rights during normal operation, listen on a port, or send telemetry.

## Run

From a PowerShell terminal opened in the repo:
~~~powershell
pwsh -NoProfile -STA -File .\ControlCenter.ps1
~~~

- **Launch** uses the registered Windows Start entry.
- **Quit / Restart** request a polite close for a single verified window in the current session. Save first. Restart only requests launch once the matched processes exit. No force kill. If an app stays in the tray, the dashboard times out and asks you to use the app's own Quit.
- **Find installer** opens Microsoft Store search. Verify the publisher. Some apps are not listed; get those from their official vendor. This does not install or update anything.
- **MCP inventory** lists names from the supported per-user Codex and OpenCode configuration files. It does not show or upload commands, tokens, arguments, environment values, or server URLs. It neither runs servers nor verifies their health. It does not scan project configs or discover tools registered by plugins behind an app.
- **No verified process found** is not proof an app is stopped. Matching uses a Windows application ID or a verified Start-menu shortcut path, not a process name alone. Some installers, tray-only apps, or higher-privilege sessions may not expose a verifiable match.

## Checks

~~~powershell
pwsh -NoProfile -File .\ControlCenter.ps1 -SelfTest
pwsh -NoProfile -File .\ControlCenter.ps1 -InventoryOnly
pwsh -NoProfile -STA -File .\ControlCenter.ps1 -UiSmoke
~~~

The smoke check builds and exercises all four views without opening or closing managed apps. Verify each app separately with no active work before relying on real restart. Next: verify the live process identity adapters, add vetted publisher/package links and explicit install previews, then add opt-in local history. A future browser preview should be read-only unless a separate authenticated local companion is designed.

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
