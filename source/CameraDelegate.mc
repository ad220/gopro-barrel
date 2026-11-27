import Toybox.Lang;

using Toybox.BluetoothLowEnergy as Ble;

module GoPro
{

typedef ScanResult as Ble.ScanResult or String;

function connect() as CameraDelegate {
    return new CameraDelegate();
}

function scan() as Array<ScanResult> {
    return [];
}

class CameraDelegate {
    function initialize() {}

    (:inline :force_dce)
    function onConnect(gopro as Camera) as Void {}

    (:inline :force_dce)
    function onPairingFailed() as Void {}

    (:inline :force_dce)
    function onDisconnect() as Void {}

    (:inline :force_dce)
    function onReceiveSetting(id as SettingId, value as Number) as Void {}

    (:inline :force_dce)
    function onReceiveAvailable(id as SettingId, values as ByteArray) as Void {}

    (:inline :force_dce)
    function onReceiveStatus(id as StatusId, value as Number) as Void {}
}

} // end of module GoPro
