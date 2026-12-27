-- The ten aliens, in the order of the wheel. A new one gets a file in lib/aliens and its name here;
-- main.luau stays as it is.
--
-- A file gives back a table with what the wheel shows (id, name, prefix, line, colours, tint, figure)
-- and, once the alien can be played, these functions. `ped` is the player, `at` where they are.
--   want(at)          its models are needed soon: start loading them. Called every frame until ready
--   ready()           true when it can be shown; false while it is on its way; false and why when it
--                     cannot come
--   start(ped)        the player is it from now on
--   update(ped, dt)   every frame. Returns whether the human is to be seen, or nil and why when it
--                     cannot go on
--   powers(ped, dt, keys)   every frame after that. `keys`: lib/keys.luau, or Keys.NONE while the keys are for
--                     something else; what is in flight goes on then. Returns a word for the player, or nil
--   stop(ped, why)    it is over, or was never chosen: take everything away. The player is given
--                     back to the game by main.luau
-- And if it needs them:
--   tick(dt)          every frame, also while the player is somebody else
--   unload()          the mod is going: the last chance to delete something
--   swims = true      it can be chosen in the water
--   rides = true      its keys work in a vehicle too
--   size              how tall it is, times human size
--   shell             the plates it comes out of: lib/shell.luau
--   pose              a clip it shows itself with after the long transformation
--   camera            { far, up }: the picture is taken from that many metres behind it and over its shoulders, for one
--                     that would fill the game's own, or be lost in it: all that lib/film.luau knows
--   close             { far, high, look }: metres, for one so small that the long transformation ends right before it
--   aloft()           whether it is off the ground, for one that the mod carries all the time
--   enter(ped, long)  it has just come out of the shell; `long`: after the long transformation, with its clip
--   hud(tint)         draws what it can do and how much energy it has: lib/powers.luau. `tint`: its colour, 0 to 1

-- In the order of the wheel. Names in full: the loader's checker cannot follow a name put together.
return {
    require("@/aliens/korzan"),
    require("@/aliens/tokmar"),
    require("@/aliens/jeodon"),
    require("@/aliens/sisvel"),
    require("@/aliens/minzu"),
    require("@/aliens/telvar"),
    require("@/aliens/velara"),
    require("@/aliens/cakin"),
    require("@/aliens/izbar"),
    require("@/aliens/deringa"),
}
