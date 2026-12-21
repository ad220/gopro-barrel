import Toybox.Lang;
import Toybox.WatchUi;
import Toybox.System;
import Toybox.Test;

using GoPro.Communication.GattProfileManager as GPM;
using GoPro.Communication.BleApiWrapper as BleAPI;
using Toybox.BluetoothLowEnergy as Ble;


module GoPro {

(:test)
module TestInit {

    function haveSameData(a as Array, b as Array) as Boolean {
        if (a.size() != b.size()) { return false; }

        for (var i=0; i<a.size(); i+=1) {
            if (!(a[i] as Object).equals(b[i] as Object)) { return false; }
        }

        return true;
    }

    class MockKeyEvent extends WatchUi.KeyEvent {
        var key as Key;
        var pressType as KeyPressType;

        (:typecheck(false))
        function initialize(key as Key, pressType as KeyPressType) {
            self.key = key;
            self.pressType = pressType;
        }

        function getKey() as Key {
            return key;
        }

        function getType() as KeyPressType {
            return pressType;
        }
    }

    class DebugCameraDelegate extends CameraDelegate {

        var queue as Array<[Symbol, Object?]>;

        function initialize() {
            CameraDelegate.initialize();

            queue = [];
        }

        function onConnect(gopro as $.GoPro.Camera) as Void {
            queue.add([:onConnect, gopro]);
        }

        function onDisconnect() as Void {
            queue.add([:onDisconnect, null]);
        }

        function onPairingFailed() as Void {
            queue.add([:onPairingFailed, null]);
        }

        function onReceiveAvailable(id as $.GoPro.SettingId, values as ByteArray) as Void {
            queue.add([:onReceiveAvailable, [id, values]]);
        }

        function onReceiveSetting(id as $.GoPro.SettingId, value as Number) as Void {
            queue.add([:onReceiveSetting, [id, value]]);
        }

        function onReceiveStatus(id as $.GoPro.StatusId, value as Number) as Void {
            queue.add([:onReceiveStatus, [id, value]]);
        }
    }

    class DebugCustomMenu extends WatchUi.CustomMenu {

        var debugItems as Array<MenuItem>;

        (:typecheck(false))
        function initialize(itemHeight, backgroundColor, options) {
            CustomMenu.initialize(itemHeight, backgroundColor, options);

            self.debugItems = mItems;
        }
    }

    class MockPreset extends Settings {
        function initialize(settings as Dictionary<SettingId, Number>) {
            Settings.initialize();

            self.settings = settings;
        }
    }

    const defaultSettings = {
        RESOLUTION        => 1,
        LENS              => Settings.WIDE,
        FRAMERATE         => 5,
        FLICKER           => Settings.HZ60,
        HYPERSMOOTH       => Settings.HS_LOW,
        LED               => Settings.LED_ON,
        PHOTO_LENS        => Settings.WIDE_FULL,
        PROTUNE           => 1,
        WHITE_BL          => 0,
        COLOR             => Settings.COLOR_FLAT,
        SHARPNESS         => Settings.SHARP_LOW,
        EV_COMP           => 4,
        ISO_MAX           => 1,
        ISO_MIN           => 8,
    };

    const defaultStatuses = {
        ENCODING            => 0,
        ENCODING_DURATION   => 0,
        SD_REMAINING        => 6942,
        BATTERY             => 42,
        PHOTOS_TAKEN        => 1234,
        PRESET_GRP          => PGRP_VIDEO,
    };

    (:initialized) var initSettings as Communication.FakeGoProDevice.FakeSettings;
    (:initialized) var initStatuses as Communication.FakeGoProDevice.FakeStatuses;

    
    (:typecheck(false))
    function initDefaults() as Void {
        var keys = defaultSettings.keys();
        initSettings = {};
        for (var i=0; i<keys.size(); i+=1) {
            initSettings.put(keys[i], defaultSettings.get(keys[i]));
        }

        keys = defaultStatuses.keys();
        initStatuses = {};
        for (var i=0; i<keys.size(); i+=1) {
            initStatuses.put(keys[i], defaultStatuses.get(keys[i]));
        }
    }

    function initFake(specs as Communication.FakeGoProSpecs.ISpecs?) as Void {
        BleAPI.timer = new Helper.TimerPool.Controller(200);

        if (specs == null) { specs = Communication.FakeGoProSpecs.getSpecsH11M(); }

        if (specs.cameraId < GP_MAX) {
            initStatuses[PRESET_GRP] = createNullObject() as Number;
            initStatuses[CAPTURE_MODE] = MODE_VIDEO;
        }

        BleAPI.device = new Communication.FakeGoProDevice(
            initSettings,
            initStatuses,
            specs
        );
    }

    function initConnection(goproId as Number) as DebugCameraDelegate{
        var delegate = new Communication.BluetoothDelegate(BleAPI.timer);
        var dlgt = new DebugCameraDelegate();
        delegate.connect(new BleAPI.MockScanResult(0, null, goproId) as Ble.ScanResult, dlgt);
        BleAPI.device.processRequests();
        return dlgt;
    }

}

} // end of module GoPro
