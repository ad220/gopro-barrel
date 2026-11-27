import Toybox.Lang;
import Helper.TimerPool;
import Helper.Sort;

using Toybox.BluetoothLowEnergy as Ble;
using GoPro.Communication.GattProfileManager as GPM;
using GoPro.ErrorManager as EM;


module GoPro {

class Camera extends Settings {

    public static const modelIdTable = [0, 12, 13, 19, 21, 22, 24, 30, 32, 33, 34, 50, 51, 55, 57, 58, 60, 62, 64, 65, 66, 70, 69, 71, 74]b;
      
    public static const modelStringTable = [
        :UnknownGP,
        4           /* 01) id:12 -> HERO4 Silver */,
        4           /* 02) id:13 -> HERO4 Black */,
        5           /* 03) id:19 -> HERO5 Black */,
        5           /* 04) id:21 -> HERO5 Session */,
        :Fusion     /* 05) id:22 -> Fusion */,
        6           /* 06) id:24 -> HERO6 Black */,
        7           /* 07) id:30 -> HERO7 Black */,
        7           /* 08) id:32 -> HERO7 White */,
        7           /* 09) id:33 -> HERO7 Silver */,
        2018        /* 10) id:34 -> HERO 2018 */,
        8           /* 11) id:50 -> HERO8 Black */,
        :MAX        /* 12) id:51 -> MAX */,
        9           /* 13) id:55 -> HERO9 Black */,
        10          /* 14) id:57 -> HERO10 Black */,
        11          /* 15) id:58 -> HERO11 Black */,
        11          /* 16) id:60 -> HERO11 Black Mini */,
        12          /* 17) id:62 -> HERO12 Black */,
        :MAX        /* 18) id:64 -> MAX2 */,
        13          /* 19) id:65 -> HERO13 Black */,
        2024        /* 20) id:66 -> HERO (2024) */,
        " Lit"      /* 21) id:70 -> HERO Lit */,
        :Mission1   /* 22) id:69 -> Mission1 Pro */,
        :Mission1   /* 23) id:71 -> Mission1 */,
        :Mission1   /* 23) id:74 -> Mission1 Pro ILS */,
    ];

    typedef TAvailableSettings as Dictionary<Number, Array<Number>>;


    private     var delegate                as Communication.CommDelegate;
    private     var decoder                 as Communication.Decoder;
    private     var goproId                 as Number;
    protected   var statuses                as Dictionary<StatusId or Number, Number>;
    protected   var availableSettings       as TAvailableSettings;
    private     var availableRatios         as TAvailableSettings;
    private     var tmpAvailableSettings    as TAvailableSettings;
    protected   var progressTimer           as TimerPool.Callback?;
    private     var description             as String;


    public function initialize(delegate as Communication.CommDelegate, goproId as Number) {
        Settings.initialize();
        
        self.delegate               = delegate;
        self.goproId                = goproId;
        self.decoder                = new Communication.Decoder(goproId);
        self.statuses               = {} as Dictionary<StatusId or Number, Number>;
        self.availableSettings      = {} as TAvailableSettings;
        self.availableRatios        = {} as TAvailableSettings;
        self.tmpAvailableSettings   = {} as TAvailableSettings;
        self.description            = ". . .";

        statuses[ENCODING] = 0;
    }

    public function registerSettings() as Void {
        decoder.enableNotifications(delegate);
        queryValues(REGISTER_STATUS, [PRESET_GRP, ENCODING, PHOTOS_TAKEN]b);
        queryValues(REGISTER_SETTING, [RESOLUTION, FRAMERATE, LENS, PHOTO_LENS]b);
        
        if (goproId == GP_MAX or goproId == GP_MAX2) {
            queryValues(REGISTER_SETTING, [CAM_MODE]b);
        }
    }


    public function sendCommand(command as CommandId) as Void {
        delegate.send(
            Communication.GattRequestQueue.WRITE_CHARACTERISTIC,
            GPM.UUID_COMMAND_CHAR,
            decoder.encodeCommand(command, self)
        );
    }

    public function sendSetting(id as SettingId, value as Number) as Void {
        settings.put(id, value);
        delegate.send(
            Communication.GattRequestQueue.WRITE_CHARACTERISTIC,
            GPM.UUID_SETTINGS_CHAR,
            decoder.encodeSettings(id, value)
        );
    }

    public function toggleSetting(id as SettingId) as Void {
        // toggle between two available setting values
        // return sent setting value

        var currentSetting = getSetting(id);
        if (id == BEEPS) {
            sendSetting(id, currentSetting == 0 ? 100 : 0);
            return;
        }

        var available = getAvailableSettings(id); 
        if (available.size() != 2) { return; }

        if (currentSetting == null) {
            EM.raise(EM.ERR_CAM | EM.SUB_CAM_NULL | 0x02 << 16, id, :WarningErr);
            return;
        }

        var index = available.indexOf(currentSetting);
        if (index == -1) {
            EM.raise(
                EM.ERR_CAM | EM.SUB_CAM_AVAIL | 0x00 << 16,
                currentSetting << 8 + id,
                :WarningErr
            );
            return;
        }

        sendSetting(id, available[index ^ 1]);
    }

    // public function sendPreset(preset as GoProPreset) as Void {
    //     var keys = [FLICKER, RESOLUTION, LENS, FRAMERATE];
    //     for (var i=0; i<keys.size(); i++) {
    //         var value = preset.getSetting(keys[i]);
    //         if (settings.get(keys[i]) != value and value != null) {
    //             sendSetting(keys[i], value);
    //         }
    //     }  
    // }

    public function queryValues(queryId as QueryId, values as ByteArray) as Void {
        delegate.send(
            Communication.GattRequestQueue.WRITE_CHARACTERISTIC,
            GPM.UUID_QUERY_CHAR,
            decoder.encodeQuery(queryId, values)
        );
    }

    public function onReceiveSetting(id as Number or SettingId, value as Number) as Void {
        settings.put(id as SettingId, value);

        if (id==RESOLUTION) {
            settings.put(RATIO, value);
            
            var tuple = RESOLUTION_MAP.get(value);
            if (tuple == null) {
                // TODO(photo): this may occur when camera is in photo mode
                EM.raise(
                    EM.ERR_CAM | EM.SUB_CAM_VAL | 0x00 << 16,
                    value << 8 + id,
                    :WarningErr
                );
                return;
            }

            var ratios = availableRatios.get(tuple >> 16);
            if (ratios != null and ratios.size() > 0) { // no error if null because available settings are requested later
                availableSettings.put(RATIO, ratios);
            }
        }
    }

    public function onReceiveStatus(id as Number or StatusId, value as Number) as Void {
        if (id == ENCODING) {
            if (progressTimer != null) { progressTimer.stop(); }
            if (value == 1) {
                statuses.put(ENCODING_DURATION, 0);
                queryValues(GET_STATUS, [ENCODING_DURATION]b);
                progressTimer = delegate.getTimer().start(method(:incrementEncodingDuration), 5, true);
            }
        }

        statuses.put(id, value);
    }

    public function onReceiveAvailable(id as Number, value as Number) as Void {
        var available = tmpAvailableSettings.get(id);
        if (available != null) {
            available.add(value);
        } else {
            tmpAvailableSettings.put(id, [value]);
        }
    }

    public function getStatus(id as StatusId or Number) as Number? {
        return statuses.get(id);
    }

    public function getAvailableSettings(id as SettingId) as Array<Number> {
        var result = availableSettings.get(id);
        return result == null ? [] as Array<Number> : result;
    }

    public function applyAvailableSettings() as Void {
        var tmpKeys = tmpAvailableSettings.keys();
        var tmpValues;
        for (var i=0; i<tmpKeys.size(); i++) {
            tmpValues = tmpAvailableSettings.get(tmpKeys[i]);
            if (tmpValues != null and tmpValues.size()>0) {
                if (tmpKeys[i]==RESOLUTION) {
                    availableRatios = {} as TAvailableSettings;
                    
                    var comp = new ResolutionComparator();
                    Sort.compatSort(tmpValues as Array, comp);
                    var currentRes = -1;
                    var currentMap = [];
                    var availableResolutions = [];
                    for (var j=0; j<tmpValues.size(); j++) {
                        var tuple = RESOLUTION_MAP.get(tmpValues[j]);
                        if (tuple == null) {
                            EM.raise(
                                EM.ERR_CAM | EM.SUB_CAM_VAL | 0x01 << 16,
                                tmpValues[j] as Number << 8 + RESOLUTION,
                                :WarningErr
                            );
                            continue;
                        }

                        if (currentRes == tuple >> 16) {
                            currentMap.add(tmpValues[j]);
                        } else {
                            currentRes = tuple >> 16;
                            currentMap = [tmpValues[j]];
                            availableRatios.put(currentRes, currentMap);
                            availableResolutions.add(tmpValues[j]);
                        }
                    }
                    availableSettings.put(RESOLUTION, availableResolutions);

                    var res = settings.get(RESOLUTION);
                    if (res != null) {
                        var tuple = RESOLUTION_MAP.get(res);
                        if (tuple == null) {
                            EM.raise(
                                EM.ERR_CAM | EM.SUB_CAM_VAL | 0x02 << 16,
                                res as Number << 8 + RESOLUTION,
                                :WarningErr
                            );
                        }
                        else {
                            var avRatios = availableRatios.get(tuple >> 16);
                            if (avRatios != null) { availableSettings.put(RATIO, avRatios); }
                        }
                    }
                } else {
                    availableSettings.put(tmpKeys[i], tmpValues);
                }
            }
        }
        tmpAvailableSettings = {} as Dictionary<Number, Array<Number>>;
    }

    public function isRecording() as Boolean {
        return statuses.get(ENCODING) == 1;
    }

    (:typecheck(false))
    public function incrementEncodingDuration() as Void {
        if (isRecording()) {
            statuses[ENCODING_DURATION]++;
            WatchUi.requestUpdate();
        }
    }

    public function getDescription() as String {
        return description;
    }

    public function updateDescription() as Void {
        if (statuses.get(PRESET_GRP) == PGRP_VIDEO) {
            description = Settings.getDescription();
        } else {
            description = getLabel(PHOTO_LENS, settings[PHOTO_LENS]) as String;
        }
    }

    public function getId() as Number {
        return goproId;
    }

    public function stopProgressTimer() as Void {
        if (progressTimer != null) {
            progressTimer.stop();
            progressTimer = null;
        }
    }

    public function getDecoder() as Communication.Decoder {
        return decoder;
    }

    public function disconnect() as Void {
        delegate.disconnect();
    }
}

} // end of module GoPro
