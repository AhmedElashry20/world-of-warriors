class_name GameCalendar
extends RefCounted
## In-game clock. Time only advances while the world is running; the speed comes from
## BalanceConfig.game_seconds_per_real_second.

const SECONDS_PER_DAY := 86400.0
const MONTH_DAYS: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]

var total_seconds: float = 0.0


static func starting(cfg: BalanceConfig) -> GameCalendar:
	var c := GameCalendar.new()
	c.total_seconds = cfg.start_hour * 3600.0
	return c


func advance_real(real_dt: float, cfg: BalanceConfig, scale: float = 1.0) -> void:
	total_seconds += maxf(0.0, real_dt) * cfg.game_seconds_per_real_second * scale


func day() -> int:
	return floori(total_seconds / SECONDS_PER_DAY)


func hour() -> float:
	return fposmod(total_seconds, SECONDS_PER_DAY) / 3600.0


## {year, month, day, hour, minute}; year 1 starts on day 0. Uses the Gregorian month table
## when the year is 365 days long, otherwise twelve equal months.
func date(cfg: BalanceConfig) -> Dictionary:
	var d := day()
	var year := floori(float(d) / cfg.days_per_year) + 1
	var doy := posmod(d, cfg.days_per_year)
	var month := 1
	if cfg.days_per_year == 365:
		for len in MONTH_DAYS:
			if doy < len:
				break
			doy -= len
			month += 1
	else:
		var mlen := ceili(cfg.days_per_year / 12.0)
		month = doy / mlen + 1
		doy = doy % mlen
	var h := hour()
	return {"year": year, "month": month, "day": doy + 1, "hour": floori(h), "minute": floori(fmod(h, 1.0) * 60.0)}
