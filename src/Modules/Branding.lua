local Constants = require(script.Parent.Constants)

if Constants.IS_LOCAL then
    -- Developer environment branding
    return {
        NAME = "Model Builder: Edited Edited Edited [DEV]",
        NAME_ABBREVIATION = "MBEEE_DEV",
    }
else
    -- Production branding
    return {
        NAME = "Model Builder: Edited Edited Edited",
        NAME_ABBREVIATION = "MBEEE",
    }
end