# Firefox

The web browser, on `Super + B`. After installing, quit Firefox completely and start it again.

## Colours

Firefox follows its **Website appearance** setting (Settings → General → Language and Appearance): Light, Dark or System. Dark is black.

The tab strip and the toolbars are bare glass over the desktop's blur, with a light veil under the tabs, the address bar, the bookmarks and the buttons; the page keeps its own background. The colours apply with Firefox's default, Light and Dark themes. Pick another theme in Settings → Extensions & Themes, and Firefox shows that one.

## Tabs

Along the top, tabs have the same width, with their title centred. The address reads centred until clicked. The page runs to the window's edges, its corners rounded with the window's.

To put the tabs down the side, right-click them and choose *Turn on vertical tabs*. `Ctrl + Alt + Z` opens or closes the sidebar.

## New tab

`Ctrl + T` opens the search field, and under it one pane:

| Part | Holds |
|---|---|
| **Pinned** | The first six pinned shortcuts, as icons, and a **+** to add one |
| **Frequent** | The six most visited sites |

- Right-click a site to pin it, edit it or remove it.
- Drag pinned shortcuts to change their order.
- The pencil, bottom right, opens Firefox's settings for the page.

The ground is plain, light or dark. Choose a wallpaper or colour with the pencil.

A new profile starts with GitHub, YouTube, ChatGPT, Gemini, Claude and Wikipedia pinned, and without sponsored sites, news stories or weather.

## After a crash

The last session is in History → Restore Previous Session.

## Settings

| To change | Edit |
|---|---|
| The browser's look | [`userChrome.css`](../../config/firefox/chrome/userChrome.css) |
| The new tab's look | [`userContent.css`](../../config/firefox/chrome/userContent.css) |
| What a new profile starts with | [`policies.json`](../../config/firefox/policies.json) |
