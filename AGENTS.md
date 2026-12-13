# Mod versions and descriptions

For every mod update, increment the integer `version` in each affected mod's `mod_info.lua` by one in the same change. This includes description-only edits, artwork, configuration, fixes and new features. Preserve the UID. Check that each changed mod has a higher version than before and that the installed version matches when deploying.

Whenever you create or change a mod, update its `mod_info.lua` description in the same change. Check it against the current behaviour and preserve credits.

Start with a short plain-language explanation of what the mod does for the player. Then use these plain-text sections in order.

- **Features** lists the capabilities using one hyphen bullet per item.
- **Configuration** explains how to use the mod, including shortcuts, settings and dependencies.
- **Mod Type** states whether it is UI only or a simulation mod, who must install it and any ranked-game restrictions.

Keep essential restrictions in the opening explanation as well. Verify the Lua metadata loads and the description matches the installed copy when deploying.
