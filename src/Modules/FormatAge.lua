local MINUTE = 60
local HOUR = 60 * MINUTE
local DAY = 24 * HOUR

--- How long ago something was, such as "5 min", "3 h", "Yesterday" or "28 Dec". `is_long` is for where
--- there's room for more: "5 min ago", "28 Dec, 17:45". Both times are in seconds since 1970.
return function(time: number, now: number, is_long: boolean?): string
	local function Format(at: number, format: string): string
		return (DateTime.fromUnixTimestamp(math.floor(at)) :: any):FormatLocalTime(format, "en-us")
	end
	local age = math.max(now - time, 0)
	local date = Format(time, "YYYY-MM-DD")

	local text
	if age < MINUTE then
		return if is_long then "just now" else "now"
	elseif age < HOUR then
		text = `{age // MINUTE} min`
	elseif date == Format(now, "YYYY-MM-DD") then
		text = `{age // HOUR} h`
	end
	if text then
		return if is_long then text .. " ago" else text
	end

	if date == Format(now - DAY, "YYYY-MM-DD") then
		text = "Yesterday"
	elseif Format(time, "YYYY") == Format(now, "YYYY") then
		text = Format(time, "D MMM")
	else
		text = Format(time, if is_long then "D MMM YYYY" else "MMM YYYY")
	end
	return if is_long then `{text}, {Format(time, "HH:mm")}` else text
end
