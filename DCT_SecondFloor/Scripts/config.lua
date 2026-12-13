-- Settings for DCT_SecondFloor. Change them, then restart the game.
return {
    -- The floor over the whole room costs this share of what the game asks for the hall it goes
    -- in (0.5 = half); the floor with the open middle costs 75% of that. Removing it pays half back.
    PriceShare = 0.5,

    -- Experimental, off: lets machines on one floor ignore the game's neighbour rules (the cell in
    -- front of sockets, a reactor's radiation zone, glow rings) for machines on the other floor.
    -- Its first version crashed the game; a crash guard switches it off again if that happens. JUST LEAVE IT OFF :)
    NeighbourRules = false,
}
