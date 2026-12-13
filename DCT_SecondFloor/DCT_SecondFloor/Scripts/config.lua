-- Settings for DCT_SecondFloor. Change them, then restart the game.
return {
    -- The floor over the whole room costs this share of what the game asks for the hall it goes
    -- in (0.5 = half); the floor with the open middle costs 75% of that. Removing it pays half back.
    PriceShare = 0.5,

    -- Radiation shielding for the floor (the third button on the card once it's built) costs this
    -- share of what the floor cost. With it, every reactor upstairs is walled in by hidden shield
    -- blocks, so its radiation no longer reaches the staff below, and building counts radiation a
    -- floor at a time.
    ShieldPriceShare = 0.25,

    -- Lets machines on one floor ignore the game's neighbour rules (the cell in front of sockets,
    -- a reactor's radiation zone, glow rings) for machines on the other floor. false switches it
    -- off. A crash guard switches it off by itself if the game ever closes while it starts up.
    NeighbourRules = true,
}
