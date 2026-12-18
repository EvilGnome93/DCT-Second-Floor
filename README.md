DCT_SecondFloor - a second floor for DataCenter Tycoon
======================================================

Adds a second floor 4.25 m up in the Datacenter Hall (the last hall), with stairs, rails along
every open edge and the hall's own floor look. Build machines on it with the game's normal build
mode.

How to use
----------
1. Stand on the ground floor where the stairs should start, facing the way they should climb.
   The stairs are 3.85 m long and start 1.5 m in front of you.

2. Open the Company menu > Locations. Under Milestones there is a "Second floor" card:
     - Whole room, a floor over the whole hall
     - 75%, open middle, the same with the middle left open, to look down through
   Click once to see the price, click again to confirm. The money is only taken if the floor
   could be built. If it can't, a message says why (stairs in the way of a machine, a machine
   too tall to fit under the floor, stairs pointing at a wall, ...).

3. Once built, the card has:
     - Lights on / off      copies of the hall's ceiling lights hung under the floor
     - Remove               takes the floor away and pays back half its price; only while
                            nothing stands upstairs
Price: half of what the game asks for the Datacenter Hall (PriceShare in Scripts\config.lua).

Good to know
------------
- The game doesn't save the floor. This mod keeps where it is in ue4ss\Mods\DCT_SecondFloor.floor.txt
  and builds it again each time you load the save. Machines upstairs are saved by the game as
  usual; without this mod they float in the air.
- Some of the game's placement rules look at the whole hall as one flat floor: "leave the cell in
  front of the sockets free", a reactor's radiation zone, reactor glow rings. So a machine
  downstairs can block a spot right above it upstairs. An experimental fix is in config.lua
  (NeighbourRules), off by default because it crashed the game in testing.
- Cables between the floors go straight through the floor.
- Wall shelves, wall signs and posters work upstairs. The game hangs them at fixed heights above the ground floor,
  so while you hold one upstairs, those heights are raised by the floor's height (wallheights.lua). Cables keep the
  game's own heights: they already count from the floor they are on.
- Single player: in co-op, other players don't see the floor.
- Files it keeps in ue4ss\Mods: DCT_SecondFloor.floor.txt (where the floor is),
  DCT_SecondFloor.floorlook.txt (the hall floor's colours, measured once),
  DCT_SecondFloor.floor.lights.txt (lights on/off).
- If the game ever closes while the floor or its lights are being built, the next start leaves
  that step out and says so in ue4ss\UE4SS.log.

Needs UE4SS 4.0. Install
Extract this folder into AITycoon\Binaries\Win64\ue4ss\Mods
