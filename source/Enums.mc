import Toybox.Lang;

module GoPro {

enum CamId {
    GP_UNKNOWN,
    GP_HERO4S,
    GP_HERO4B,
    GP_HERO5B,
    GP_HERO5S,
    GP_FUSION,
    GP_HERO6B,
    GP_HERO7B,
    GP_HERO7W,
    GP_HERO7S,
    GP_HERO2018,
    GP_HERO8,
    GP_MAX,
    GP_HERO9,
    GP_HERO10,
    GP_HERO11,
    GP_HERO11M,
    GP_HERO12,
    GP_MAX2,
    GP_HERO13,
    GP_HERO2024,
    GP_HEROLIT,
    GP_MISSION1PRO,
    GP_MISSION1,
    GP_MISSION1PROILS,
}


enum QueryId {
    GET_SETTING             = 0x12,
    GET_STATUS              = 0x13,
    GET_SETTING_2B          = 0x15,
    GET_STATUS_2B           = 0x16,
    GET_AVAILABLE           = 0x32,
    REGISTER_SETTING        = 0x52,
    REGISTER_STATUS         = 0x53,
    REGISTER_SETTING_2B     = 0x55,
    REGISTER_STATUS_2B      = 0x56,
    REGISTER_AVAILABLE      = 0x62,
    UNREGISTER_SETTING      = 0x72,
    UNREGISTER_STATUS       = 0x73,
    UNREGISTER_SETTING_2B   = 0x75,
    UNREGISTER_STATUS_2B    = 0x76,
    UNREGISTER_AVAILABLE    = 0x82,
    NOTIF_SETTING           = 0x92,
    NOTIF_STATUS            = 0x93,
    NOTIF_SETTING_2B        = 0x95,
    NOTIF_STATUS_2B         = 0x96,
    NOTIF_AVAILABLE         = 0xA2,
}

enum SettingId {
    RESOLUTION  = 2,
    FRAMERATE   = 3,
    FOV         = 4,    // deprecated for lens
    ISO_MAX     = 13,
    PHOTO_RES   = 17,   // deprecated for photo lens
    FORMAT      = 57,   // deprecated for anti-flicker
    EIS         = 78,   // deprecated for hypersmooth
    GPS         = 83,
    BEEPS_OLD   = 87,   // deprecated for beeps (< max2)
    LED         = 91,
    ISO_MIN     = 102,
    PROTUNE     = 114,
    WHITE_BL    = 115,
    COLOR       = 116,
    SHARPNESS   = 117,
    EV_COMP     = 118,
    LENS        = 121,
    PHOTO_LENS  = 122,
    FLICKER     = 134,
    HYPERSMOOTH = 135,
    LENS_MODE   = 142,  // deprecated for camera mode
    CAM_MODE    = 194,
    BEEPS       = 216,

    RATIO       = -1
}

enum StatusId {
    // OVERHEATING         = 6,
    // BUSY                = 8,
    ENCODING            = 10,
    ENCODING_DURATION   = 13,
    SD_REMAINING        = 35,
    PHOTOS_TAKEN        = 38,
    CAPTURE_MODE        = 43,   // deprecated for preset group
    BATTERY             = 70,
    // READY               = 82,
    // COLD                = 85,
    PRESET_GRP          = 96,
}

enum CommandId {
    CMD_SHUTTER         = 0x01,
    CMD_SWITCH_MODE     = 0x02, // deprecated for load preset group
    CMD_SLEEP           = 0x05,
    CMD_HILIGHT         = 0x18,
    CMD_LOAD_PGRP       = 0x3E,
}

enum CaptureMode {
    MODE_VIDEO,
    MODE_PHOTO,
    MODE_MULTISHOT,
}

enum PresetGroup {
    PGRP_VIDEO      = 1000,
    PGRP_PHOTO      = 1001,
    PGRP_TIMELAPSE  = 1002,
}


} // end of module GoPro