import Toybox.Lang;
import Toybox.System;

using Toybox.BluetoothLowEnergy as Ble;
using GoPro.Communication.BleApiWrapper as BleAPI;
using GoPro.Communication.GattProfileManager as GPM;

module GoPro {

module Communication {

(:debug :bluetooth)
class FakeGoProDevice {

    typedef FakeSettings as Dictionary<Number or SettingId, Number or Number>;
    typedef FakeStatuses as Dictionary<Number or StatusId, Number>;

    var settings as FakeSettings;
    var statuses as FakeStatuses;
    var specs as FakeGoProSpecs.ISpecs;

    var notifSettings as ByteArray;
    var notifStatuses as ByteArray;
    var notifAvailable as ByteArray;

    var gpControlService as BleAPI.MockService?;
    var gpQueryResponseChar as BleAPI.MockCharacteristic?;

    var autoSleepTimer as Helper.TimerPool.Callback?;
    var hilightCount as Number = 0;

    typedef Message as [GPM.GoProUuid, ByteArray];
    var requests as Array<Message>;
    var processingRequests as Boolean;

    public function initialize(
            settings as FakeSettings,
            statuses as FakeStatuses,
            specs as FakeGoProSpecs.ISpecs
        ) {
        self.settings = settings;
        self.statuses = statuses;
        self.specs = specs;

        self.notifSettings = []b;
        self.notifStatuses = []b;
        self.notifAvailable = []b;
        self.requests = [];
        self.processingRequests = false;

        resetSleepTimer();
    }

    // GATT profiles are registered by BluetoothDelegate.initialize, which may run
    // after this device is created, so services cannot be built in initialize.
    private function ensureServices() as Void {
        if (gpControlService != null) { return; }

        var device = new BleAPI.MockDevice();
        var service = new BleAPI.MockService(Ble.stringToUuid(GPM.GOPRO_CONTROL_SERVICE), device);
        gpControlService = service;
        gpQueryResponseChar = new BleAPI.MockCharacteristic(
            GPM.getUuid(GPM.UUID_QUERY_RESPONSE_CHAR),
            service
        );
    }

    private function resetSleepTimer() as Void {
        if (autoSleepTimer != null) {
            autoSleepTimer.stop();
        }
        autoSleepTimer = BleAPI.timer.start(method(:sleep), 40, false);
    }

    public function sleep() as Void {
        ensureServices();
        var service = gpControlService as BleAPI.MockService;
        service.device.connected = false;
        BleAPI.delegate.onConnectedStateChanged(
            service.device as Ble.Device,
            Ble.CONNECTION_STATE_DISCONNECTED
        );
        if (autoSleepTimer != null) {
            autoSleepTimer.stop();
            autoSleepTimer = null;
        }
    }

    public function onSend(msg as Message) as Void {
        requests.add(msg);
    }

    public function processRequests() as Void {
        ensureServices();
        processingRequests = true;
        while (requests.size() > 0) {
            processMsg(requests[0]);
            requests.remove(requests[0]);
        }
        processingRequests = false;
    }

    private function processMsg(msg as Message) as Void {
        var uuid = msg[0];
        var data = msg[1];
        var response;
        resetSleepTimer();
        
        switch (uuid) {
            case GPM.UUID_QUERY_CHAR:
                var queryId = data[1];
                var decoder = null;
                data = data.slice(2, null);

                switch (queryId) {
                    case GET_SETTING:
                    case GET_SETTING_2B:
                    case REGISTER_SETTING:
                    case REGISTER_SETTING_2B:
                    case UNREGISTER_SETTING:
                    case UNREGISTER_SETTING_2B:
                        decoder = method(:onReceiveSetting);
                        break;
                    case GET_STATUS:
                    case GET_STATUS_2B:
                    case REGISTER_STATUS:
                    case REGISTER_STATUS_2B:
                    case UNREGISTER_STATUS:
                    case UNREGISTER_STATUS_2B:
                        decoder = method(:onReceiveStatus);
                        break;
                    case GET_AVAILABLE:
                    case REGISTER_AVAILABLE:
                    case UNREGISTER_AVAILABLE:
                        decoder = method(:onReceiveAvailable);
                        break;
                    default:
                        // System.println("[DBG WARN]  Unknown queryId: " + queryId.toNumber());
                }
                var isQuery2B = queryId & 0x0F > 3;
                if (decoder instanceof Method) {
                    response = [queryId, 0x00]b;
                    for (var i=0; i<data.size(); i+=1) {
                        if (isQuery2B) { i+=1; }
                        decoder.invoke(data[i], response, queryId);
                    }
                    responseSplitter(GPM.UUID_QUERY_RESPONSE_CHAR, response);
                }
                break;

            case GPM.UUID_COMMAND_CHAR:
                var commandId = data[1];
                switch (commandId) {
                    case CMD_SHUTTER:
                        var mode = specs.cameraId < GP_HERO8
                            ? CAPTURE_MODE
                            : PRESET_GRP;
                        mode = statuses[mode] as Number;

                        if (mode & 1 == MODE_VIDEO) {
                            statuses.put(ENCODING, data[3]);
                            responseSplitter(GPM.UUID_COMMAND_RESPONSE_CHAR, [1, 0]b);
                            if (notifStatuses.indexOf(ENCODING) != -1) {
                                BleAPI.delegate.onCharacteristicChanged(
                                    gpQueryResponseChar as Ble.Characteristic,
                                    [0x05, NOTIF_STATUS, 0x00, ENCODING, 0x01, data[3]]b
                                );
                            }
                        } else {
                            var pt = 1 + statuses[PHOTOS_TAKEN] as Number;
                            statuses[PHOTOS_TAKEN] = pt;
                            if (notifStatuses.indexOf(PHOTOS_TAKEN) != -1) {
                                BleAPI.delegate.onCharacteristicChanged(
                                    gpQueryResponseChar as Ble.Characteristic,
                                    [0x08, NOTIF_STATUS, 0x00, PHOTOS_TAKEN, 0x04, 0, 0, pt >> 8, pt & 0xFF]b
                                );
                            }
                        }
                        break;

                    case CMD_HILIGHT:
                        responseSplitter(GPM.UUID_COMMAND_RESPONSE_CHAR, [commandId, 0]b);
                        hilightCount += 1;
                        break;

                    case CMD_SLEEP:
                        sleep();
                        break;

                    case CMD_SWITCH_MODE:
                        var modeId = CAPTURE_MODE;
                        statuses.put(modeId, data[3]);
                        if (notifStatuses.indexOf(modeId) != -1) {
                            responseSplitter(
                                GPM.UUID_QUERY_RESPONSE_CHAR,
                                [NOTIF_STATUS, 0x00, modeId, 1, data[3]]b
                            );
                        }
                        break;

                    case CMD_LOAD_PGRP:
                        var grpId = PRESET_GRP;
                        statuses.put(grpId, data[5] << 8 + data[6]);
                        if (notifStatuses.indexOf(grpId) != -1) {
                            responseSplitter(
                                GPM.UUID_QUERY_RESPONSE_CHAR,
                                [NOTIF_STATUS, 0x00, grpId, 4, data[3], data[4], data[5], data[6]]b
                            );
                        }
                        break;

                    default:
                        break;
                }
                break;

            case GPM.UUID_SETTINGS_CHAR:
                var minSettingChanged = 0xFF;
                response = [NOTIF_SETTING, 0x00]b;
                for (var i=1; i<data.size(); i+=2+data[i+1]) {
                    var id = data[i];

                    if (id == 0xFF) {
                        i += 2;
                        id = data[i];
                    }

                    var idx = Decoder.OLD_SETTINGS.indexOf(id);
                    if (idx != -1) { id = Decoder.NEW_SETTINGS[idx]; }
                    if (id == BEEPS_OLD) { id = BEEPS; }
                    if (id == LENS_MODE) { id = CAM_MODE; }

                    var value = data[i+2];
                    var available = availableValues(id);

                    if (available.size() == 0 or available.indexOf(value) != -1) {
                        settings.put(id, value);
                        if (notifSettings.indexOf(id) != -1) {
                            response.addAll([data[i], 0x01, value]);
                        }
                        minSettingChanged = id == RESOLUTION ? id : \
                                            id == LENS and minSettingChanged != RESOLUTION ? id : \
                                            id == FRAMERATE and minSettingChanged==0xFF ? id : minSettingChanged;
                    }
                }
                responseSplitter(GPM.UUID_SETTINGS_RESPONSE_CHAR, [1, 0]b);
                if (response.size()>2) {
                    responseSplitter(GPM.UUID_QUERY_RESPONSE_CHAR, response);
                }

                response = [NOTIF_AVAILABLE, 0x00]b;
                var iter;
                var j;
                var res = settings.get(RESOLUTION) as Number; // could be null
                var lens = settings.get(LENS) as Number; // could be null
                switch (minSettingChanged) {
                    case RESOLUTION:
                        iter = specs.availableSettingsMap.get(res);
                        if (iter == null) { throw new Exception(); }

                        iter = iter.keys();
                        if (iter.indexOf(lens) == -1) {
                            settings.put(LENS, iter[0]);
                        }
                        if (notifAvailable.indexOf(LENS) != -1) {
                            var lensId = specs.cameraId < GP_MAX
                                ? FOV : LENS;

                            for (j=0; j<iter.size(); j++) {
                                response.addAll([lensId, 0x01, iter[j]]);
                            }
                        }
                    case LENS:
                        if (notifAvailable.indexOf(FRAMERATE) != -1) {
                            iter = specs.availableSettingsMap.get(res);
                            iter = iter!=null ? iter.get(lens) : null;
                            for (j=0; iter!=null and j<iter.size(); j++) {
                                response.addAll([FRAMERATE, 0x01, iter[j]]);
                            }
                        }
                        break;
                    default:
                        break;
                }
                if (response.size()>2) {
                    responseSplitter(GPM.UUID_QUERY_RESPONSE_CHAR, response);
                }
                break;

            default:
                // System.println("[DBG WARN]  Unknown UUID" + uuid);
                break;
        }
        // garminDevice.whenCharacteristicWrite(uuid, Ble.STATUS_SUCCESS);
    }

    private function responseSplitter(uuid as GPM.GoProUuid, response as ByteArray) as Void {
        ensureServices();
        var length = response.size();

        uuid = GPM.getUuid(uuid);
        var characteristic = new BleAPI.MockCharacteristic(uuid, gpControlService as BleAPI.MockService) as Ble.Characteristic;

        if (length<20) {
            BleAPI.delegate.onCharacteristicChanged(characteristic, [length]b.addAll(response));
        }
        BleAPI.delegate.onCharacteristicChanged(characteristic, [0x20 | (0x1F & (length>>8)), 0xFF & length]b.addAll(response.slice(0, 18)));
        var counter = 0;
        response = response.slice(18, null);
        while (response.size()>0) {
            BleAPI.delegate.onCharacteristicChanged(characteristic, [0x80 | 0x0F & counter]b.addAll(response.slice(0,19)));
            response = response.slice(19, null);
            counter++;
        }
    }

    private function updateNotif(notifs as ByteArray, query as Number, value as Number) as Void {
        if (query>=80 and notifs.indexOf(value)==-1) {
            notifs.add(value); 
        } else if (query>=0x70) {
            notifs.remove(value);
        }
    }

    public function onReceiveSetting(id as Number, response as ByteArray, query as Number) as Void {
        var internalId = id;

        var idx = Decoder.OLD_SETTINGS.indexOf(id);
        if (idx != -1) { internalId = Decoder.NEW_SETTINGS[idx]; }
        if (id == BEEPS_OLD) { internalId = BEEPS; }
        if (id == LENS_MODE) { internalId = CAM_MODE; }

        updateNotif(notifSettings, query, internalId);
        if (query >= 0x70) { return; }

        var value = settings.get(internalId);
        if (value == null) {
            // System.println("[DBG WARN]  onReceiveSetting null value, id="+id);
            return;
        }

        if (specs.cameraId >= GP_MISSION1PRO) { response.addAll([0xFF, 0]); }
        response.addAll([id, 0x01, value]b);
    }

    public function onReceiveStatus(id as Number, response as ByteArray, query as Number) as Void {
        updateNotif(notifStatuses, query, id);
        if (query >= 0x70) { return; }

        if (specs.cameraId >= GP_MISSION1PRO) { response.addAll([0xFF, 0]); }

        if (id == SD_REMAINING
            or id == ENCODING_DURATION
            or id == PHOTOS_TAKEN
            or id == PRESET_GRP)
        {
            response.addAll([id, 0x04]b);
            var valueN = statuses.get(id);
            var valueB = [0,0,0,0]b;

            if (valueN == null) {
                // System.println("[DBG WARN]  onReceiveStatus null value, id="+id);
                return;
            }

            valueB.encodeNumber(valueN, Lang.NUMBER_FORMAT_UINT32, {:endianness => Lang.ENDIAN_BIG});
            response.addAll(valueB);
        } else {
            response.addAll([id, 0x01, statuses.get(id) as Number]b);
        }
    }
    
    public function onReceiveAvailable(id as Number, response as ByteArray, query as Number) as Void {
        var internalId = id;

        var idx = Decoder.OLD_SETTINGS.indexOf(id);
        if (idx != -1) { internalId = Decoder.NEW_SETTINGS[idx]; }

        updateNotif(notifAvailable, query, internalId);
        if (query >= 0x70) { return; }

        var available = availableValues(internalId);
        for (var i=0; i<available.size(); i++) {
            if (specs.cameraId >= GP_MISSION1PRO) { response.addAll([0xFF, 0]); }
            response.addAll([id, 0x01, available[i]]b);
        }
    }

    private function availableValues(internalId as Number) as ByteArray {
        var available = []b;
        switch (internalId) {
            case RESOLUTION:
                available = specs.availableSettingsMap.keys();
                break;
            case LENS:
                available = specs.availableSettingsMap.get(settings.get(RESOLUTION) as Number); // could be null
                available = available !=null ? available.keys() : []b;
                break;
            case FRAMERATE:
                available = specs.availableSettingsMap.get(settings.get(RESOLUTION) as Number); // could be null
                available = available != null ? available.get(settings.get(LENS) as Number) : []b; // could be null
                if (available == null) { available = []b; }
                break;
            case LED:
                available = specs.availableLed;
                break;
            case GPS:
                available = specs.availableGps;
                break;
            case FLICKER:
                available = specs.availableFlicker;
                break;
            case HYPERSMOOTH:
                available = specs.availableHypersmooth;
                break;
            case BEEPS:
                available = specs.availableBeeps;
                break;
            case PHOTO_LENS:
                available = specs.availablePhotoLens;
                break;
            case PROTUNE:
                available = specs.availableProtune;
                break;
            case WHITE_BL:
                available = specs.availableWhiteBl;
                break;
            case COLOR:
                available = specs.availableColor;
                break;
            case SHARPNESS:
                available = specs.availableSharpness;
                break;
            case EV_COMP:
                available = specs.availableEvComp;
                break;
            case ISO_MAX:
                available = specs.availableIsoMax;
                break;
            case ISO_MIN:
                available = specs.availableIsoMin;
                break;
            default:
                // System.println("[DBG WARN]  Wrong id");
                break;
        }
        if (available instanceof Array) { available = []b.addAll(available as Array); }
        return available;
    }

    function setSetting(id as SettingId or Number, value as Number) as Void {
        var msg = specs.cameraId < GP_MISSION1PRO ? [3]b : [5, 0xFF, 0]b;

        if (specs.cameraId < GP_MAX) {
            var idx = Decoder.NEW_SETTINGS.indexOf(id);
            if (idx != -1) { id = Decoder.OLD_SETTINGS[idx]; }
        }

        msg.addAll([id, 1, value]);
        onSend([GPM.UUID_SETTINGS_CHAR, msg]);
    }

    function setStatus(id as Number, value as Number) as Void {
        statuses.put(id, value);

        var notif = [NOTIF_STATUS, 0, id]b;
        if (id == SD_REMAINING or id == ENCODING_DURATION) {
            var valueB = [0,0,0,0]b;
            valueB.encodeNumber(value, Lang.NUMBER_FORMAT_UINT32, {:endianness => Lang.ENDIAN_BIG});
            notif.add(4).addAll(valueB);
        } else {
            notif.addAll([1, value]b);
        }
        
        responseSplitter(GPM.UUID_QUERY_RESPONSE_CHAR, notif);
    }
}

} // end of module Communication

} // end of module GoPro
