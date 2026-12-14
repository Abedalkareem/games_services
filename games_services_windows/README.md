# games_services_windows

The Windows implementation of [games_services](https://pub.dev/packages/games_services),
backed by Steam and PlayFab. It is endorsed by `games_services`, so you do not
add it yourself.

See [docs/windows.md](https://github.com/Abedalkareem/games_services/blob/develop/docs/windows.md) for setup and usage.

## Releasing

Publish in this order, with all three pubspecs at the same version:
`games_services_platform_interface`, then `games_services_windows`, then
`games_services`. Publish the interface first so the other two can resolve it.
