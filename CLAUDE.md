# Notes for agents

- A deploy takes the server down for about 10 seconds. That's fine: devices
  already on the tailnet stay connected. Don't delay, batch or avoid deploys
  because of it.
- Prefer built-in commands to raw API calls where they are easier to read, such as
  `gh pr merge` instead of `gh api -X PUT .../merge`.
