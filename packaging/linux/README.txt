Rogue TV — Linux bundle
=======================

Run:
  ./rogue-client

Runtime requirements:
  - GTK 3
  - libmpv (for example the Arch "mpv" package, or libmpv on other distros)
  - a working X11 or Wayland/XWayland session

The executable expects the adjacent lib/ and data/ directories. Keep the
whole extracted folder together.

Optional desktop integration:
  - install rogue-client.png into your icon theme as "rogue-client"
  - install rogue-client.desktop into ~/.local/share/applications/
  - put this folder on PATH, or symlink ./rogue-client into ~/.local/bin

Favourites, watch progress and recents are stored per panel account under the
app support directory. No telemetry and no streaming credentials are sent to
the developer.
