# 🔧 Loot Trail 1.5.4

Stops the "No player named X is currently playing" spam in chat.

## 🐛 Fixed
- **Share with friends:** Loot Trail kept sending its hidden messages to Battle.net friends' characters the game can't deliver to, and each try printed an error. It now skips friends on the other faction or in another region.
- **Friends who can't be reached:** Loot Trail stops after one failed try, and starts again when they log back in or their Loot Trail contacts yours. The error from its own hidden messages no longer shows in chat.

If you turned **Share with friends** off because of this, you can turn it back on in Config > Co-op.

## 📥 How to update
Update on CurseForge, or download **LootTrail-1.5.4.zip** below and put the **LootTrail** folder in `World of Warcraft\_forever_\Interface\AddOns`, replacing the old one. Your codes and settings stay. Then `/reload`.
