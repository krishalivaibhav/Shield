# PilotBridge

Lets ShieldPilot use your Claude subscription instead of an API key. The extension sends tasks to this helper on `127.0.0.1:47823`; it runs `claude -p` (Claude Code, your login) with an MCP server (`mcp.mjs`) whose browser tools are relayed back to the extension. Only Safari extension origins are accepted. Usage counts against your normal Claude limits. In the extension, leave the API key empty to use the bridge.

Run once (until you close the terminal): `node Tools/PilotBridge/bridge.mjs`

Auto-start at login (LaunchAgent):
```sh
cp Tools/PilotBridge/com.krishalivaibhav.pilotbridge.plist ~/Library/LaunchAgents/
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.krishalivaibhav.pilotbridge.plist
```
- Restart: `launchctl kickstart -k gui/$(id -u)/com.krishalivaibhav.pilotbridge`
- Remove: `launchctl bootout gui/$(id -u)/com.krishalivaibhav.pilotbridge && rm ~/Library/LaunchAgents/com.krishalivaibhav.pilotbridge.plist`
- Every browser action is also recorded, one JSON line each with secrets masked, in `~/Library/Application Support/PilotBridge/actions.log` (rotated to `actions.log.1` at 5 MB).
- The LaunchAgent runs the copy in `~/Library/Application Support/PilotBridge/`: after changing the bridge, copy `bridge.mjs`, `mcp.mjs`, `redact.mjs` and `safari.mjs` there and restart it.
- Log: /tmp/pilotbridge.log. The plist hardcodes the nvm node path (v20.20.2); edit it if node moves.
