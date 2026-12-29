// The cells of T_Touch and T_Pads, in their order (written by Tools/draw_hands.py: not by hand).
static constexpr int32 CellsAcross = 8;

static const TCHAR* const TouchCells[] = {
	TEXT("disc"), TEXT("ring"), TEXT("ring_bold"), TEXT("glow"), TEXT("shade"), TEXT("chevrons"), TEXT("lock"), TEXT("cross_out"),
	TEXT("goggles"), TEXT("eat"), TEXT("drink"), TEXT("fire"), TEXT("aim"), TEXT("jump"), TEXT("crouch"), TEXT("prone"),
	TEXT("reload"), TEXT("grenade"), TEXT("smoke"), TEXT("flash"), TEXT("swap"), TEXT("fists"), TEXT("use"), TEXT("pickup"),
	TEXT("enter"), TEXT("revive"), TEXT("heal"), TEXT("boost"), TEXT("pause"), TEXT("map"), TEXT("view"), TEXT("look"),
	TEXT("lean_l"), TEXT("lean_r"), TEXT("bag"), TEXT("talk"), TEXT("run"), TEXT("keep"),
};
static constexpr int32 TouchRows = 8;

static const TCHAR* const PadsCells[] = {
	TEXT("round"), TEXT("round_edge"), TEXT("bumper"), TEXT("bumper_edge"), TEXT("trigger"), TEXT("trigger_edge"), TEXT("stick"), TEXT("stick_press"),
	TEXT("pill"), TEXT("shape_down"), TEXT("shape_right"), TEXT("shape_left"), TEXT("shape_up"), TEXT("face_down"), TEXT("face_right"), TEXT("face_left"),
	TEXT("face_up"), TEXT("pad_up"), TEXT("pad_down"), TEXT("pad_left"), TEXT("pad_right"), TEXT("pad_all"), TEXT("menu"), TEXT("windows"),
	TEXT("dots"), TEXT("gamepad"), TEXT("finger"), TEXT("mouse"),
};
static constexpr int32 PadsRows = 4;
