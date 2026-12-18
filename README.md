# Claude Usage

Noctalia bar widget showing your Claude 5-hour session and weekly usage limits, read via the Claude Code OAuth token in `~/.claude/.credentials.json`. Polls every 2 minutes; click to refresh.

## Install

```sh
ln -s ~/Projects/noctalia-claude-usage ~/.local/share/noctalia/plugins/claude-usage
```

Then in `~/.config/noctalia/config.toml` add `"local/claude-usage"` to `[plugins].enabled` and:

```toml
[widget.claude]
type = "local/claude-usage:bar"
```
