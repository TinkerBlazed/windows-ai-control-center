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

The smoke check builds and populates both tabs without opening or closing managed apps. Verify each app separately with no active work before relying on real restart. Next: verify the live process identity adapters, add vetted publisher/package links and explicit install previews, then add opt-in local history. A future browser preview should be read-only unless a separate authenticated local companion is designed.

