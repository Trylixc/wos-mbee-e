-- What a model is made of before it's turned into parts

--- A block, or a wedge: half a block, with a slope from the end of `Up` to the far end of `Back`.
--- The right angle of a wedge is at the bottom of its back, as it is for Roblox's.
export type Piece = {
    IsWedge: boolean,
    Center: vector,
    -- Two of its sides. The third one, `Right`, is at a right angle to both.
    Up: vector,
    Back: vector,
    Height: number, -- Along `Up`
    Length: number, -- Along `Back`
    -- A plate is as thick as the user wants, and on the inside of the surface. `Center` is on the surface.
    -- For anything solid this is how wide it is.
    Outward: vector?,
    Width: number?,
}

return nil
