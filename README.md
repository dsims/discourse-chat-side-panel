# Chat Side Panel

**Discourse Theme Component**

Adds a new **"Side Panel"** mode alongside Discourse's standard **"Drawer"** and **"Full-Page"** chat modes. **Side Panel** docks chat as a persistent, collapsible, and resizable right-hand panel on desktop.

## Features

- **Default-open on desktop:** Opens automatically on wide viewports straight into your active/default channel (closed by default for logged-out visitors).
- **Mode switching:** Toggle via the header chat icon, switch to Drawer or Full-Page from the panel navbar, and dock back via the **Dock to side panel** button.
- **Channel & DM switcher:** Scrollable header dropdown with unread badges plus quick links to Channel settings, Browse channels, and New message.
- **User-resizable width:** Left-edge drag and keyboard resize handle persisted in `localStorage`.
- **Native chat features:** Supports Discourse's inline threads, pinned message bar, in-channel search, and left-nav channel switching.
- **Anonymous chat discovery:** Optionally adds the header chat icon for logged-out visitors on desktop and mobile (when public anonymous chat is enabled).
- **Plugin-aware:** Automatically yields to `live` rooms and `discourse-events` livestream chats so only one chat view is ever open.

## Theme Component Settings

These settings are scoped to this theme component (**Admin → Themes → Components → Discourse Chat Side Panel**) and only affect the side panel—they do not alter Discourse's built-in drawer or full-page chat settings.

| Setting | Default | Description |
| --- | --- | --- |
| `default_open` | `true` | Open the chat side panel automatically for first-time logged-in desktop visitors. |
| `default_open_for_anon` | `false` | Open the chat side panel automatically for logged-out visitors (when public anonymous chat is enabled). |
| `show_header_icon_for_anon` | `false` | Show the header chat toggle icon for logged-out visitors (when public anonymous chat is enabled). |
| `default_channel_id` | `0` | Default public channel ID (`0` picks the first available channel). |
| `default_width` | `360` | Default width in px. |
| `min_width` | `280` | Minimum resizable width in px. |
| `max_width` | `600` | Maximum resizable width in px. |
| `min_viewport_width` | `1200` | Minimum viewport width in px for side panel mode. |
| `allow_resize` | `true` | Enable drag-to-resize handle on the left edge. |

## How it works

Instead of reusing Discourse's `<ChatDrawer />`, this component embeds Discourse's native chat components (`<ChatChannel>`, `<ChatThread>`, `<ChatNavbar>`, etc.) directly in a right-hand panel—the same pattern used by Discourse's `live` and `discourse-events` plugins. Discourse's built-in Drawer and Full-Page modes remain untouched and coexist cleanly.
