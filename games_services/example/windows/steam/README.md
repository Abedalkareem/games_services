# Steam setup for the example

1. Copy `steam_api64.dll` from your Steamworks SDK (`redistributable_bin/win64/`)
   into this folder. It is git-ignored and must never be committed.
2. `steam_appid.txt` holds `480` (Valve's Spacewar test app). Replace it with your
   own app ID for a real game.
3. Start the Steam client and sign in, then run the example with the default
   `GS_WINDOWS_SERVICE=steam`.

Spacewar IDs used by the example: achievement `ACH_WIN_ONE_GAME`, leaderboard
`Feet Traveled`.
