import Toybox.Lang;

using Toybox.BluetoothLowEnergy as Ble;
using GoPro.Communication.GattProfileManager as GPM;
using GoPro.ErrorManager as EM;


module GoPro {

module Communication {

class Decoder {

    private static enum QueryType {
        QTYPE_SETTING,
        QTYPE_STATUS,
        QTYPE_AVAILABLE,
    }

    public static const OLD_SETTINGS   = [
        FOV,
        FORMAT,
        EIS,
        PHOTO_RES,
    ]b;

    public static const NEW_SETTINGS   = [
        LENS,
        FLICKER,
        HYPERSMOOTH,
        PHOTO_LENS,
    ]b;

    // pairing finish loadout as per open gopro spec, with phoneName="garmin"
    // see https://gopro.github.io/OpenGoPro/docs/ble/protocol/protobuf#requestpairingfinish
    public static const PAIRING_FINISH =
        [0x0C, 0x03, 0x01, 0x08, 0x00, 0x12, 0x06,
         0x67, 0x61, 0x72, 0x6D, 0x69, 0x6E]b;


    private var goproId             as Number;
    private var queryResponseBuffer as ByteArray?;
    private var queryResponseLength as Number?;

    function initialize(goproId as Number) {
        self.goproId = goproId;
    }


    (:bluetooth)
    static function getGoProId(device as Ble.ScanResult) as Number {
        var raw_id = device.getRawData()[13];
        var id = Camera.modelIdTable.indexOf(raw_id);
        if (id == -1) {
            EM.raise(EM.ERR_CAM | EM.SUB_CAM_ID | 0x0F << 16, raw_id, :SilentErr);
            id = 0;
        }
        return id;
    }

    (:inline)
    function enableNotifications(dlgt as Communication.CommDelegate) as Void {
        dlgt.send(GattRequestQueue.REGISTER_NOTIFICATION, GPM.UUID_COMMAND_RESPONSE_CHAR, [0x01, 0x00]b);
        dlgt.send(GattRequestQueue.REGISTER_NOTIFICATION, GPM.UUID_SETTINGS_RESPONSE_CHAR, [0x01, 0x00]b);
        dlgt.send(GattRequestQueue.REGISTER_NOTIFICATION, GPM.UUID_QUERY_RESPONSE_CHAR, [0x01, 0x00]b);
    }

    function encodeSettings(id as SettingId, value as Number) as ByteArray {

        if (goproId < GP_MAX2) {
            if      (id == BEEPS)      { id = BEEPS_OLD; }
            else if (id == CAM_MODE)   { id = LENS_MODE; }

            else if (goproId < GP_MAX) {
                var idx = NEW_SETTINGS.indexOf(id);
                if (idx != -1) { id = OLD_SETTINGS[idx]; }
            }
        }
        var request = goproId >= GP_MISSION1PRO ?
            [0x05, 0xFF, 0x00]b : [0x03]b;
        request.addAll([id as Number, 0x01, value]b);

        return request;
    }

    function decodeSettings(id as Number or SettingId, value as ByteArray)
            as [Number or SettingId, Number]
    {
        var idx = OLD_SETTINGS.indexOf(id);
        if (idx != -1) { id = NEW_SETTINGS[idx]; }

        else if (id == BEEPS_OLD) { id = BEEPS; }
        else if (id == LENS_MODE) { id = CAM_MODE; }
       return [id, value[0]];
    }

    function encodeCommand(command as CommandId, gopro as Camera) as ByteArray {
        var request = [0xFF, command as Number]b;

        if      (command == CMD_SHUTTER) {
            request.addAll([0x01, gopro.isRecording() ? 0x00 : 0x01]);
        }
        else if (command == CMD_LOAD_PGRP) {
            var mode = gopro.getStatus(PRESET_GRP);
            if (mode == null) { mode = PGRP_PHOTO; }

            if (goproId < GP_MAX) {
                request[1] = CMD_SWITCH_MODE;
                request.addAll([0x01, mode & 1 ^ 1]);
            } else {
                request.addAll([0x04, 0, 0, PGRP_VIDEO >> 8, mode & 1 ^ PGRP_PHOTO & 0xFF]);
            }
        }

        request[0] = request.size()-1;
        return request;
    }

    function decodeStatus(id as Number or StatusId, value as ByteArray)
        as [Number or StatusId,  Number]
    {
        if (id == CAPTURE_MODE) {
            return [PRESET_GRP, value[0] & 1 + PGRP_VIDEO];
        }

        if (id == ENCODING_DURATION
            or id == SD_REMAINING
            or id == PHOTOS_TAKEN
            or id == PRESET_GRP)
        {
            value = value.decodeNumber(Lang.NUMBER_FORMAT_UINT32, {:endianness => Lang.ENDIAN_BIG})
                         .toNumber();
        } else {
            value = value[0];
        }

        return [id, value];
    }

    function encodeQuery(queryId as QueryId, values as ByteArray) as ByteArray {
        var idsSize = values.size();
        var request = [idsSize + 1, queryId as Number]b;

        if (goproId >= GP_MISSION1PRO) {
            idsSize *= 2;

            if ((queryId & 0x1F) ^ 0x02 != 0 and queryId != 0x32) { queryId += 3; }
            request = [idsSize + 1, queryId as Number]b;

            var idsBuffer = new [idsSize]b;

            for (var i=0; i<idsSize; i+=2) {
                idsBuffer[i+1]  = values[i >> 1];
            }

            values = idsBuffer;
        }

        if (queryId & 0xF == 0x2 and goproId < GP_MAX2) {
            var idx = values.indexOf(BEEPS);
            if (idx != -1) { values[idx] = BEEPS_OLD; }

            idx = values.indexOf(CAM_MODE);
            if (idx != -1) { values[idx] = LENS_MODE; }

            if (goproId < GP_MAX) {
                for (var i=0; i<NEW_SETTINGS.size(); i+=1) {
                    idx = values.indexOf(NEW_SETTINGS[i]);
                    if (idx != -1) { values[idx] = OLD_SETTINGS[i]; }
                }
            }
        }

        if (goproId < GP_HERO8 and queryId & 0xF == 0x3) {
            var idx = values.indexOf(PRESET_GRP);
            if (idx != -1) { values[idx] = CAPTURE_MODE; }
        }

        request.addAll(values);
        return request;
    }

    function decodeQuery(response as ByteArray, gopro as Camera) as Void {
        if      (response[0] & 0xe0 == 0x00) { // 5-bit length packets
            readTLVMessage(response.slice(1, null), gopro);
        }
        else if (response[0] & 0xe0 == 0x20) { // 13-bit length packet
            queryResponseLength = ((response[0] & 0x1f) << 8) + response[1];
            queryResponseBuffer = response.slice(2, null);
        }
        else if (response[0] & 0xe0 == 0x40) { // 16-bit length packet
            queryResponseLength = (response[1] << 8) + response[2];
            queryResponseBuffer = response.slice(3, null);
        }
        else if ((response[0] & 0x80) == 0x80) { // Continuation packet
            if (queryResponseBuffer == null) {
                EM.raise(EM.ERR_MSG | EM.SUB_MSG_STRUCT | 0x03 << 16, 0, :WarningErr);
                return;
            }

            queryResponseBuffer.addAll(response.slice(1, null));
            if (queryResponseBuffer.size() == queryResponseLength) {
                readTLVMessage(queryResponseBuffer, gopro);
            }
        }
    }

    private function readTLVMessage(message as ByteArray, gopro as Camera) as Void {
        if (message.size()<2) {
            // System.println("[WARNING]   TLV Message too short");
            return;
        }

        var queryId = message[0];
        var status = message[1];
        var data = message.slice(2, null);
        var queryType = null;

        if (status != 0) {
            // Error flag switched to warning because never raised as of v4.2.7
            EM.raise(EM.ERR_MSG | EM.SUB_MSG_STATUS | 0x00 << 16, 0, :WarningErr);
            // System.println("[WARNING]   Wrong query status received from camera, value: " + status);
        }

        var mask = queryId & 0x1F;
        if      (mask ^ 0x12 == 0 and queryId != 0x32 or mask ^ 0x15 == 0)  { queryType = QTYPE_SETTING; }
        else if (mask ^ 0x13 == 0 or mask ^ 0x16 == 0)                      { queryType = QTYPE_STATUS; }
        else if (mask ^ 0x02 == 0 or queryId == 0x32)                       { queryType = QTYPE_AVAILABLE; }
        else {
            // Error flag switched to warning because never raised as of v4.2.7
            // Now raised in v4.3.0
            EM.raise(EM.ERR_MSG | EM.SUB_MSG_QUERY | 0x00 << 16, queryId, :WarningErr);
            // System.println("[WARNING]   Unknown queryId: " + queryId);
            return;
        }

        var type;
        var length;
        var value;
        var tuple;
        var decoder = queryType == QTYPE_STATUS ? :decodeStatus : :decodeSettings;
        var receiver = [:onReceiveSetting, :onReceiveStatus, :onReceiveAvailable][queryType];

        for (var i=0; i<data.size(); i+=2+length) {
            type = data[i];
            if (type == 0xFF) {
                i += 2;

                try { type = data[i]; } catch (ex) {
                    EM.raise(EM.ERR_MSG | EM.SUB_MSG_STRUCT | 0x05 << 16, 0, :WarningErr);
                    break;
                }
            }

            try { length = data[i+1]; } catch (ex) {
                EM.raise(EM.ERR_MSG | EM.SUB_MSG_STRUCT | 0x04 << 16, 0, :WarningErr);
                break;
            }

            if (length == 0) {
                EM.raise(EM.ERR_MSG | EM.SUB_MSG_STRUCT | queryType << 16, type, :SilentErr);
                continue;
            }

            value = data.slice(i+2, i+2+length);

            tuple = method(decoder).invoke(type, value) as [Number, Number];
            gopro.method(receiver).invoke(tuple[0], tuple[1]);
        }

        if (receiver == :onReceiveAvailable) {
            gopro.applyAvailableSettings();
        } else {
            gopro.updateDescription();
        }
        // TODO(grc)
        // getApp().viewController.update();
    }

    (:inline)
    public function decodeMessage(charId as GPM.GoProUuid, msg as ByteArray, gopro as Camera) as Void {
        if (charId == GPM.UUID_QUERY_RESPONSE_CHAR) {
            decodeQuery(msg,gopro);
        }
    }
}

} // end of module Communication

} // end of module GoPro
