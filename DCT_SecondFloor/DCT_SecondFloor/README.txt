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
     - Shield radiation     an upgrade (click twice): reactors upstairs are walled in, so their
                            radiation no longer reaches the staff below (see below)
     - Remove               takes the floor away and pays back half of what it and its
                            shielding cost; only while nothing stands upstairs
Price: half of what the game asks for the Datacenter Hall (PriceShare in Scripts\config.lua).
Shielding: a quarter of what the floor cost (ShieldPriceShare).

Good to know
------------
- The game doesn't save the floor. This mod keeps where it is in ue4ss\Mods\DCT_SecondFloor.floor.txt
  and builds it again each time you load the save. Machines upstairs are saved by the game as
  usual; without this mod they float in the air.
- Some of the game's placement rules look at the whole hall as one flat floor: "leave the cell in
  front of the sockets free", a reactor's radiation zone, reactor glow rings. So a machine
  downstairs could block a spot right above it upstairs. The mod lets such a spot through when
  every machine the game complains about stands on the other floor (NeighbourRules in
  Scripts\config.lua; set it to false to switch this off). Radiation counts this way only once
  the floor is shielded. Anything else the game refuses stays refused. If the game ever closes
  while this starts up, it switches itself off and says so in ue4ss\UE4SS.log.
- The shielding walls in every reactor upstairs with rings of the game's own shield blocks,
  hidden and not in your way, built at no cost (the game only counts shields it lists as built).
  The mod rebuilds them whenever a reactor upstairs is placed, moved or removed. The game works
  radiation out on one flat map, so the rings keep those reactors' radiation from staff upstairs
  too. Reactors downstairs aren't walled in: their radiation still reaches upstairs.
- The game saves the rings like anything built: half-height shield blocks and posts around the
  reactors upstairs, which show for a few seconds after loading until the mod replaces them. To
  take the mod out, remove the floor (or its reactors) and save first, or they stay. A layout
  blueprint copied around a reactor upstairs takes its ring pieces along.
- Cables between the floors go straight through the floor.
- Single player: in co-op, other players don't see the floor.
- Files it keeps in ue4ss\Mods: DCT_SecondFloor.floor.txt (where the floor is),
  DCT_SecondFloor.floorlook.txt (the hall floor's colours, measured once),
  DCT_SecondFloor.floor.lights.txt (lights on/off), and, only if a crash guard switched something
  off, DCT_SecondFloor.floor.rules.txt and DCT_SecondFloor.floor.rings.txt (delete to try again).
- If the game ever closes while the floor, its lights or the shield rings are being built, the
  next start leaves that step out and says so in ue4ss\UE4SS.log.

Needs UE4SS 4.0. Install
Extract this folder into AITycoon\Binaries\Win64\ue4ss\Mods
