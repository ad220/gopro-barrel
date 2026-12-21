import Toybox.Lang;
import Toybox.Test;
import Toybox.System;

using Toybox.BluetoothLowEnergy as Ble;
using GoPro.Communication.BleApiWrapper as BleAPI;
using GoPro.Communication.GattProfileManager as GPM;

module GoPro {

(:test :bluetooth)
module GoProCameraTest {
    
    /* 
        TODO(test):

        [ ] test command
            * sleep
            * keep alive (use sink, without timer loop)
        [ ] test unknown status ids (useful ?)
        [ ] test init / deinit for intended behavior, blocked msg, camera crash, request fail  
        [ ] test unregister settings, status, available (with sink, useful ?)
    */

    const testDeviceIds = [
        GP_HERO5S,
        GP_HERO11M,
        // GP_MAX2,
        GP_MISSION1PRO,
    ];

    const testDeviceSpecs = [
        new Lang.Method(Communication.FakeGoProSpecs, :getSpecsH5S),
        new Lang.Method(Communication.FakeGoProSpecs, :getSpecsH11M),
        // new Lang.Method(Communication.FakeGoProSpecs, :getSpecsMAX2),
        new Lang.Method(Communication.FakeGoProSpecs, :getSpecsM1Pro),
    ] as Array<Method() as Communication.FakeGoProSpecs.ISpecs>;

    const testDeviceNames = [
        "HERO5 Session",
        "HERO11 Mini",
        // "MAX2",
        "Mission1 Pro",
    ];

    function logDeviceError(logger as Logger, message as String, k as Number) as Void {
        logger.error(message);
        logger.error("with gopro: " + testDeviceNames[k]);
    }

    function expectedSettingRequest(id as Number, value as Number, k as Number) as ByteArray {
        k = testDeviceIds[k];
        if      (k == GP_MISSION1PRO or k == GP_MISSION1) {
            return [5, 0xFF, 0, id, 1, value]b;
        }
        else if (k < GP_MAX) {
            if      (id == LENS)          { id = FOV; }
            else if (id == FLICKER)       { id = FORMAT; }
            else if (id == HYPERSMOOTH)   { id = EIS; }
            else if (id == PHOTO_LENS)    { id = PHOTO_RES; }
        }
        return [3, id, 1, value]b;
    }

    class MockBluetoothDelegate extends Communication.BluetoothDelegate {

        function initialize(timer as Helper.TimerPool.Controller) {
            BluetoothDelegate.initialize(timer);
        }

        function getDevice() as Ble.Device? {
            return self.camera;
        }
        
        function getKeepAliveTimer() as Helper.TimerPool.Callback? {
            return self.keepAliveTimer;
        }

        function getQueue() as Communication.GattRequestQueue? {
            return self.requestQueue;
        }
    }

    class UnpairOrderDelegate extends MockBluetoothDelegate {

        var unpairSeenWhileConnected as Boolean = false;

        function initialize() {
            MockBluetoothDelegate.initialize(BleAPI.timer);
        }

        function onConnectedStateChanged(device as Ble.Device, state as Ble.ConnectionState) as Void {
            if (state == Ble.CONNECTION_STATE_DISCONNECTED) {
                // Records whether the link was still up when the
                // unpair callback fired. With the correct order
                // (unpair before CameraDelegate.disconnect), the
                // delegate is still connected here; with the reversed
                // order it is already torn down.
                unpairSeenWhileConnected = isConnected();
            }
            BluetoothDelegate.onConnectedStateChanged(device, state);
        }
    }

    const expectedPairingFinish = [0x0C, 0x03, 0x01, 0x08, 0x00, 0x12, 0x06, 0x67, 0x61, 0x72, 0x6D, 0x69, 0x6E]b;

    (:test)
    function testModelIds(logger as Logger) as Boolean {
        return Camera.modelIdTable.size() == Camera.modelStringTable.size(); 
    }


    (:test)
    function testConnectionSuccess(logger as Logger) as Boolean {
        TestInit.initDefaults();
        TestInit.initFake(null);

        BleAPI.pairedDevices = [];
        
        var result = true;
        var delegate = new MockBluetoothDelegate(BleAPI.timer);
        var camDlgt = new TestInit.DebugCameraDelegate();
        delegate.connect(new BleAPI.MockScanResult(0, null, GP_HERO11M) as Ble.ScanResult, camDlgt);

        if (delegate.getDevice() == null) {
            logger.error("Delegate's BLE device is null after connection");
            result = false;
        }
        
        if (delegate.isPairing()) {
            logger.error("Pairing timer should be null after connection");
            result = false;
        }
        
        if (!(delegate.getQueue() instanceof Communication.GattRequestQueue)) {
            logger.error("Request queue not properly initialized");
            result = false;
        }

        if (camDlgt.queue.size() < 1 or camDlgt.queue[0][0] != :onConnect or !(camDlgt.queue[0][1] instanceof Camera)) {
            logger.error("Bad onConnect camera delegate callback");
            result = false;
        }

        if (!result) { return result; }
        camDlgt.queue = [];
        delegate.disconnect();
        
        if (delegate.getDevice() != null) {
            logger.error("Delegate's BLE device is not null after disconnect");
            result = false;
        }
        
        if (delegate.getQueue() != null) {
            logger.error("Request queue should be null after disconnect");
            result = false;
        }
        
        if (BleAPI.pairedDevices.size() > 0) {
            logger.error("There is still at least one device paired in the API");
            result = false;
        }

        if (camDlgt.queue.size() < 1 or camDlgt.queue[0][0] != :onDisconnect) {
            logger.error("Bad onConnect camera delegate callback");
            result = false;
        }

        return result;
    }

    
    (:test)
    function testDisconnect(logger as Logger) as Boolean {
        TestInit.initDefaults();
        TestInit.initFake(null);

        BleAPI.pairedDevices = [];

        var delegate = new UnpairOrderDelegate();
        var camDlgt =  new TestInit.DebugCameraDelegate();
        delegate.connect(new BleAPI.MockScanResult(0, null, GP_HERO11M) as Ble.ScanResult, camDlgt);

        var device = delegate.getDevice();
        if (device == null) {
            logger.error("Delegate's BLE device is null after connection");
            return false;
        }

        delegate.disconnect();

        var result = true;

        if (device.isConnected()) {
            logger.error("BLE device is still connected after disconnect");
            result = false;
        }

        if (BleAPI.pairedDevices.indexOf(device) != -1) {
            logger.error("BLE device was not unpaired after disconnect");
            result = false;
        }

        if (delegate.getDevice() != null) {
            logger.error("Delegate's BLE device is not null after disconnect");
            result = false;
        }

        if (delegate.getQueue() != null) {
            logger.error("Request queue should be null after disconnect");
            result = false;
        }

        // Regression check for the glance ghost keep-alive: unpairing must
        // happen before CameraDelegate.disconnect(), because the latter
        // triggers System.exit when launched from the glance, so anything
        // placed after it (e.g. unpairDevice) never runs.
        if (!delegate.unpairSeenWhileConnected) {
            logger.error("Device was unpaired after teardown instead of before it");
            result = false;
        }

        return result;
    }


    (:test)
    function testPairingFail(logger as Logger) as Boolean {
        TestInit.initDefaults();
        TestInit.initFake(null);

        BleAPI.pairedDevices = [];
        BleAPI.connectionStatus = Ble.CONNECTION_STATE_REJECTED;
        
        var result = true;
        var delegate = new MockBluetoothDelegate(BleAPI.timer);
        var camDlgt = new TestInit.DebugCameraDelegate();
        delegate.connect(new BleAPI.MockScanResult(0, null, GP_HERO11) as Ble.ScanResult, camDlgt);

        // following can't be tested as in a debug run, pairing fail occurs in the call stack of pairDevice()
        // thus BluetoothDelegate.camera is not modified after the pairDevice affectation and never set to null 

        /* 
        if (delegate.getDevice() != null) {
            logger.error("Delegate's BLE device isn't null after failed connection");
            result = false;
        }

        if (BleAPI.pairedDevices.size() > 0) {
            logger.error("There is still at least one device paired in the API");
            result = false;
        }
        */
        
        if (delegate.isPairing()) {
            logger.error("Pairing timer should be null after pairing failed");
            result = false;
        }
        
        if (delegate.getQueue() != null) {
            logger.error("Request queue should be null after pairing failed");
            result = false;
        }

        BleAPI.connectionStatus = Ble.CONNECTION_STATE_CONNECTED;
        return result;
    }


    (:test)
    function testAsyncDisconnect(logger as Logger) as Boolean {
        TestInit.initDefaults();
        TestInit.initFake(null);

        BleAPI.pairedDevices = [];
        
        var result = true;
        var delegate = new MockBluetoothDelegate(BleAPI.timer);
        var camDlgt = new TestInit.DebugCameraDelegate();
        delegate.connect(new BleAPI.MockScanResult(0, null, GP_HERO11) as Ble.ScanResult, camDlgt);
        
        BleAPI.delegate.onConnectedStateChanged(
            delegate.getDevice() as Ble.Device,
            Ble.CONNECTION_STATE_DISCONNECTED
        );

        if (delegate.getDevice() != null) {
            logger.error("Delegate's BLE device is not null after disconnect");
            result = false;
        }
        
        if (delegate.getQueue() != null) {
            logger.error("Request queue should be null after disconnect");
            result = false;
        }
        
        if (BleAPI.pairedDevices.size() > 0) {
            logger.error("There is still at least one device paired in the API");
            result = false;
        }

        return result;
    }


    (:test)
    function testPairingFinish(logger as Logger) as Boolean {
        TestInit.initDefaults();
        TestInit.initFake(null);

        BleAPI.pairedDevices = [];

        var delegate = new MockBluetoothDelegate(BleAPI.timer);
        var camDlgt = new TestInit.DebugCameraDelegate();
        delegate.connect(new BleAPI.MockScanResult(0, null, GP_HERO11) as Ble.ScanResult, camDlgt);

        var device = BleAPI.device as Communication.FakeGoProDevice;

        if (device.requests.size() > 0 && device.requests[0][0].equals(GPM.UUID_NETWORK_CHAR)) {
            logger.error("Pairing finish should not be sent unless connecting from the scan menu");
            delegate.disconnect();
            return false;
        }

        delegate.disconnect();
        return true;
    }


    (:test)
    function testPairingFinishOnScan(logger as Logger) as Boolean {
        TestInit.initDefaults();
        TestInit.initFake(null);

        BleAPI.pairedDevices = [];

        var delegate = new MockBluetoothDelegate(BleAPI.timer);
        delegate.setNeedsSetup(true);
        var camDlgt = new TestInit.DebugCameraDelegate();
        delegate.connect(new BleAPI.MockScanResult(0, null, GP_HERO11) as Ble.ScanResult, camDlgt);

        var device = BleAPI.device as Communication.FakeGoProDevice;

        if (device.requests.size() < 1) {
            logger.error("No request queued for pairing finish");
            delegate.disconnect();
            return false;
        }

        var sent = device.requests[0];
        if (!sent[0].equals(GPM.UUID_NETWORK_CHAR) or !sent[1].equals(expectedPairingFinish)) {
            logger.error("Wrong pairing finish request, expected: " \
                            + [GPM.UUID_NETWORK_CHAR, expectedPairingFinish] + ", got: " + sent);
            delegate.disconnect();
            return false;
        }

        delegate.disconnect();
        return true;
    }


    (:test)
    function testPairingFinishNotRepeatedOnReconnect(logger as Logger) as Boolean {
        TestInit.initDefaults();
        TestInit.initFake(null);

        BleAPI.pairedDevices = [];
        
        var camDlgt = new TestInit.DebugCameraDelegate();
        var delegate = new MockBluetoothDelegate(BleAPI.timer);
        delegate.setNeedsSetup(true);
        delegate.connect(new BleAPI.MockScanResult(0, null, GP_HERO11M) as Ble.ScanResult, camDlgt);

        var device = BleAPI.device as Communication.FakeGoProDevice;
        if (device.requests.size() < 1 or !device.requests[0][0].equals(GPM.UUID_NETWORK_CHAR)) {
            logger.error("Pairing finish was not sent on the scan menu connection");
            delegate.disconnect();
            return false;
        }

        // reconnect from the stored device, without going through the scan menu
        delegate.disconnect();
        BleAPI.pairedDevices = [];
        device.requests = [];
        delegate.connect(new BleAPI.MockScanResult(0, null, GP_HERO11M) as Ble.ScanResult, camDlgt  );

        if (device.requests.size() > 0 && device.requests[0][0].equals(GPM.UUID_NETWORK_CHAR)) {
            logger.error("Pairing finish should not be repeated on reconnect");
            delegate.disconnect();
            return false;
        }

        delegate.disconnect();
        return true;
    }


    (:test)
    function testKeepAlive(logger as Logger) as Boolean {
        var result = true;

        for (var k=0; k<testDeviceIds.size(); k+=1)
        { // start of testDevice loop

        TestInit.initDefaults();
        TestInit.initFake(testDeviceSpecs[k].invoke());

        BleAPI.pairedDevices = [];

        var delegate = new MockBluetoothDelegate(BleAPI.timer);
        var camDlgt = new TestInit.DebugCameraDelegate();
        delegate.connect(new BleAPI.MockScanResult(0, null, testDeviceIds[k]) as Ble.ScanResult, camDlgt);

        var device = BleAPI.device as Communication.FakeGoProDevice;
        var camera = camDlgt.queue[0][1] as Camera;
        
        camera.queryValues(REGISTER_SETTING, [LED]b);
        device.processRequests();

        device.requests = [];

        delegate.keepAlive();

        if (device.requests.size() != 1) {
            logDeviceError(logger, "Keep alive should queue exactly 1 request, got: " + device.requests.size(), k);
            delegate.disconnect();
            return false;
        }

        var expected = [GPM.UUID_SETTINGS_CHAR, expectedSettingRequest(LED, 0x42, k)];
        var sent = device.requests[0];
        if (!sent[0].equals(expected[0]) or !sent[1].equals(expected[1])) {
            logDeviceError(logger, "Wrong keep alive request, expected: " + expected + ", got: " + sent, k);
            result = false;
        }

        device.processRequests();

        var led = camera.getSetting(LED);
        if (led != TestInit.defaultSettings[LED]) {
            logDeviceError(logger, "Keep alive should not change the LED setting, expected: " \
                                    + TestInit.defaultSettings[LED] as Number + ", got: " + led, k);
            result = false;
        }

        delegate.disconnect();

        } // end of testDevice loop

        return result;
    }


    (:test)
    function testSendSetting(logger as Logger) as Boolean {

        for (var k=0; k<testDeviceIds.size(); k+=1)
        { // start of testDevice loop

        TestInit.initDefaults();
        TestInit.initFake(testDeviceSpecs[k].invoke());
        var dlgt = TestInit.initConnection(testDeviceIds[k]);

        var device = BleAPI.device as Communication.FakeGoProDevice;
        var camera = dlgt.queue[0][1] as Camera;
        
        var ids = [RESOLUTION, LENS, FRAMERATE, HYPERSMOOTH, FLICKER];
        var values = [1, 3, 5, 1, Settings.PAL ]; // 4K 16:9, SuperView, 60fps, Low, 50Hz

        device.requests = [];

        for (var i=0; i<ids.size(); i+=1) {
            camera.sendSetting(ids[i], values[i]);
        }

        for (var i=0; i<ids.size(); i+=1) {
            var expectedRequest = [GPM.UUID_SETTINGS_CHAR, expectedSettingRequest(ids[i], values[i], k)];
            if (
                !device.requests[i][0].equals(expectedRequest[0]) or
                !device.requests[i][1].equals(expectedRequest[1])
            ) {
                logDeviceError(logger, "Wrong request sent, expected: " + expectedRequest + ", got: " + device.requests[i], k);
                return false;
            }
        }

        for (var i=0; i<ids.size(); i+=1) {
            var camSetting = camera.getSetting(ids[i]);
            if (camSetting != values[i]) {
                logDeviceError(logger, "Setting was not stored correctly, id: " + ids[i] \
                                        + ", expected: " + values[i] \
                                        + ", got: " + camSetting, k);
                return false;
            }
        }

        } // end of testDevice loop
        return true;
    }

    
    (:test)
    function testSendPreset(logger as Logger) as Boolean {
        for (var k=0; k<testDeviceIds.size(); k+=1)
        { // start of testDevice loop
        
        TestInit.initDefaults();
        TestInit.initFake(testDeviceSpecs[k].invoke());
        var dlgt = TestInit.initConnection(testDeviceIds[k]);

        var device = BleAPI.device as Communication.FakeGoProDevice;
        var camera = dlgt.queue[0][1] as Camera;

        device.requests = [];

        var settings = {
            FLICKER       => Settings.HZ50,
            RESOLUTION    => 9,
            LENS          => Settings.LINEAR,
            FRAMERATE     => 9
        };
        
        var preset = new TestInit.MockPreset(settings as Dictionary<SettingId, Number>);
        camera.sendPreset(preset);

        var ids = [FLICKER, RESOLUTION, LENS, FRAMERATE];
        var values = [Settings.HZ50, 9, Settings.LINEAR, 9];

        if (device.requests.size() != ids.size()) {
            logDeviceError(logger, "Wrong number of requests, expected 4, got: " + device.requests.size(), k);
            return false;
        }

        for (var i=0; i<ids.size(); i+=1) {
            var expectedRequest = [GPM.UUID_SETTINGS_CHAR, expectedSettingRequest(ids[i], values[i], k)];
            if (
                !device.requests[i][0].equals(expectedRequest[0]) or
                !device.requests[i][1].equals(expectedRequest[1])
            ) {
                logDeviceError(logger, "Wrong request sent, expected: " + expectedRequest + ", got: " + device.requests[i], k);
                return false;
            }
        }

        for (var i=0; i<ids.size(); i+=1) {
            if (camera.getSetting(ids[i]) != values[i]) {
                logDeviceError(logger, "Setting was not stored correctly", k);
                return false;
            }
        }

        } // end of testDevice loop

        return true;
    }

        
    (:test)
    function testNotifSettings(logger as Logger) as Boolean {
        var ret = true;

        for (var k=0; k<testDeviceIds.size(); k+=1)
        { // start of testDevice loop

        TestInit.initDefaults();
        TestInit.initFake(testDeviceSpecs[k].invoke());
        var dlgt = TestInit.initConnection(testDeviceIds[k]);

        var camera = dlgt.queue[0][1] as Camera;
        
        var ids = [
            RESOLUTION,
            LENS,
            FLICKER,
            FRAMERATE,
            HYPERSMOOTH,
        ];
        var values = [
            9,
            k == 0 ? Settings.LINEAR : Settings.SUPERVIEW,
            k == 1 ? Settings.HZ50 : Settings.PAL,
            6,
            Settings.HS_OFF,
        ]; // 1080p 50fps

        camera.queryValues(REGISTER_SETTING, []b.addAll(ids));
        
        for (var i=0; i<ids.size(); i+=1) {
            BleAPI.device.setSetting(ids[i], values[i]);
        }

        BleAPI.device.processRequests();

        for (var i=0; i<ids.size(); i+=1) {
            var camSetting = camera.getSetting(ids[i]);
            if (camSetting != values[i]) {
                logDeviceError(logger, "Setting was not updated correctly id: " + ids[i] \
                                        + ", expected: " + values[i] \
                                        + ", got: " + camSetting, k);
                ret = false;
            }
        }

        } // end of testDevice loop

        return ret;
    }
    

    (:test)
    function testRequestStatus(logger as Logger) as Boolean {
        var result = true;

        for (var k=0; k<testDeviceIds.size(); k+=1)
        { // start of testDevice loop

        TestInit.initDefaults();
        TestInit.initFake(testDeviceSpecs[k].invoke());
        var dlgt = TestInit.initConnection(testDeviceIds[k]);

        var camera = dlgt.queue[0][1] as Camera;

        camera.queryValues(GET_STATUS, [BATTERY, SD_REMAINING]b);

        BleAPI.device.processRequests();
        
        var battery = camera.getStatus(BATTERY);
        if (battery != 42) {
            logDeviceError(logger, "Wrong battery percentage, expected 42, got: " + battery, k);
            result = false;
        }

        var sd = camera.getStatus(SD_REMAINING);
        if (sd != 6942) {
            logDeviceError(logger, "Wrong battery percentage, expected 6942, got: " + sd, k);
            result = false;
        }

        } // end of testDevice loop

        return result;
    }


    (:test)
    function testNotifStatus(logger as Logger) as Boolean {
        var result = true;

        for (var k=0; k<testDeviceIds.size(); k+=1)
        { // start of testDevice loop

        TestInit.initDefaults();
        TestInit.initFake(testDeviceSpecs[k].invoke());
        var dlgt = TestInit.initConnection(testDeviceIds[k]);

        var camera = dlgt.queue[0][1] as Camera;

        camera.queryValues(REGISTER_STATUS, [
            BATTERY,
            SD_REMAINING
        ]b);

        BleAPI.device.processRequests();
        
        var battery = camera.getStatus(BATTERY);
        if (battery != 42) {
            logDeviceError(logger, "Wrong battery percentage, expected 42, got: " + battery, k);
            result = false;
        }

        var sd = camera.getStatus(SD_REMAINING);
        if (sd != 6942) {
            logDeviceError(logger, "Wrong battery percentage, expected 6942, got: " + sd, k);
            result = false;
        }
        
        BleAPI.device.setStatus(BATTERY, 90);
        BleAPI.device.setStatus(SD_REMAINING, 7200);

        BleAPI.device.processRequests();
        
        battery = camera.getStatus(BATTERY);
        if (battery != 90) {
            logDeviceError(logger, "Wrong battery percentage, expected 90, got: " + battery, k);
            result = false;
        }

        sd = camera.getStatus(SD_REMAINING);
        if (sd != 7200) {
            logDeviceError(logger, "Wrong battery percentage, expected 7200, got: " + sd, k);
            result = false;
        }

        } // end of testDevice loop

        return result;
    }

    
    (:test)
    function testRequestAvailable(logger as Logger) as Boolean {
        var result = true;

        for (var k=0; k<testDeviceIds.size(); k+=1)
        { // start of testDevice loop

        TestInit.initDefaults();
        TestInit.initFake(testDeviceSpecs[k].invoke());
        var dlgt = TestInit.initConnection(testDeviceIds[k]);

        var camera = dlgt.queue[0][1] as Camera;
                
        camera.queryValues(REGISTER_SETTING, [RESOLUTION]b);
        camera.queryValues(
            GET_AVAILABLE,
            [
                RESOLUTION,
                LENS,
                FRAMERATE,
                HYPERSMOOTH
            ]b
        );

        BleAPI.device.processRequests();

        var expectedFramerates = [
            [8, 9],
            [8, 1, 10, 9, 5, 2, 6],
            [0, 13, 1, 2, 5, 6, 8, 9, 10]
        ];
        var expectedRatios = [
            [1],
            [28, 18, 1],
            [109, 112, 1],
        ];
        var expectedHypersmooth = [[
            Settings.HS_OFF,
            Settings.HS_LOW
        ],  [
            Settings.HS_OFF,
            Settings.HS_LOW,
            Settings.HS_BOOST,
            Settings.HS_AUTO_BOOST,
        ], [
            Settings.HS_OFF,
            Settings.HS_LOW,
            Settings.HS_AUTO_BOOST,
        ]];
        
        var availableFramerates = camera.getAvailableSettings(FRAMERATE);
        if (!TestInit.haveSameData(availableFramerates as Array, expectedFramerates[k] as Array)) {
            logDeviceError(logger, "Wrong available framerates, expected: " + expectedFramerates[k] + ", got: " + availableFramerates, k);
            result = false;
        }

        var availableRatios = camera.getAvailableSettings(RATIO);
        Helper.Sort.compatSort(availableRatios as Array, new RatioComparator());
        if (!TestInit.haveSameData(availableRatios as Array, expectedRatios[k] as Array)) {
            logDeviceError(logger, "Wrong available ratios, expected: " + expectedRatios[k] + ", got: " + availableRatios, k);
            result = false;
        }

        var availableHypersmooth = camera.getAvailableSettings(HYPERSMOOTH);
        if (!TestInit.haveSameData(availableHypersmooth as Array, expectedHypersmooth[k] as Array)) {
            logDeviceError(logger, "Wrong available hypersmooth, expected: " + expectedHypersmooth[k] + ", got: " + availableHypersmooth, k);
            result = false;
        }

        } // end of testDevice loop
        

        return result;
    }


    (:test)
    function testNotifAvailable(logger as Logger) as Boolean {
        var result = true;

        for (var k=0; k<testDeviceIds.size(); k+=1)
        { // start of testDevice loop

        TestInit.initDefaults();
        TestInit.initFake(testDeviceSpecs[k].invoke());
        var dlgt = TestInit.initConnection(testDeviceIds[k]);

        var camera = dlgt.queue[0][1] as Camera;
                
        camera.queryValues(REGISTER_SETTING, [RESOLUTION, LENS]b);
        camera.queryValues(
            REGISTER_AVAILABLE,
            [
                RESOLUTION,
                LENS,
                FRAMERATE,
                HYPERSMOOTH
            ]b
        );

        BleAPI.device.processRequests();

        BleAPI.device.setSetting(RESOLUTION, 9);
        BleAPI.device.setSetting(LENS, Settings.LINEAR);
        BleAPI.device.setSetting(FLICKER, Settings.HZ60);
        BleAPI.device.setSetting(FRAMERATE, 5);

        BleAPI.device.processRequests();

        var expectedFramerates = [
            [5, 6, 8, 9, 10],
            [0, 1, 2, 5, 6, 8, 9, 10, 13],
            [18, 15, 0, 13, 1, 2, 5, 6, 8, 9, 10],
        ];
        var expectedRatios = [
            [8, 9],
            [9],
            [110, 9],
        ];
        
        var availableFramerates = camera.getAvailableSettings(FRAMERATE);
        if (!TestInit.haveSameData(availableFramerates as Array, expectedFramerates[k] as Array)) {
            logDeviceError(logger, "Wrong available framerates, expected: " + expectedFramerates[k] + ", got: " + availableFramerates, k);
            result = false;
        }

        var availableRatios = camera.getAvailableSettings(RATIO);
        Helper.Sort.compatSort(availableRatios as Array, new RatioComparator());
        if (!TestInit.haveSameData(availableRatios as Array, expectedRatios[k] as Array)) {
            logDeviceError(logger, "Wrong available ratios, expected: " + expectedRatios[k] + ", got: " + availableRatios, k);
            result = false;
        }

        } // end of testDevice loop

        return result;
    }

    
    (:test)
    function testUnexpectedAvailable(logger as Logger) as Boolean {
        var result = true;
        TestInit.initDefaults();
        
        TestInit.initFake(new Communication.FakeGoProSpecs.SpecsUnknown());

        var dlgt = TestInit.initConnection(GP_HERO11M);

        var camera = dlgt.queue[0][1] as Camera;
                
        camera.queryValues(
            REGISTER_AVAILABLE,
            [
                RESOLUTION,
                LENS,
                FRAMERATE,
                HYPERSMOOTH
            ]b
        );

        BleAPI.device.processRequests();

        BleAPI.device.setSetting(RESOLUTION, 42);
        BleAPI.device.setSetting(LENS, 220);
        BleAPI.device.setSetting(FRAMERATE, 28);

        BleAPI.device.processRequests();

        var expectedFramerates = [20,21,22,28];
        var expectedRatios = [];
        
        var availableFramerates = camera.getAvailableSettings(FRAMERATE);
        if (!TestInit.haveSameData(availableFramerates as Array, expectedFramerates as Array)) {
            logger.error("Wrong available framerates, expected: " + expectedFramerates + ", got: " + availableFramerates);
            result = false;
        }

        var availableRatios = camera.getAvailableSettings(RATIO);
        if (!TestInit.haveSameData(availableRatios as Array, expectedRatios as Array)) {
            logger.error("Wrong available ratios, expected: " + expectedRatios + ", got: " + availableRatios);
            result = false;
        }

        return result;
    }


    (:test)
    function testShutterCommands(logger as Logger) as Boolean {
        var result = true;
        TestInit.initDefaults();
        TestInit.initFake(null);
        var dlgt = TestInit.initConnection(GP_HERO11M);
        
        var camera = dlgt.queue[0][1] as Camera;
        camera.queryValues(REGISTER_STATUS, [ENCODING]b);
        BleAPI.device.processRequests();

        if (camera.isRecording()) {
            logger.error("Default camera is not supposed to be recording after init");
            return false;
        }

        camera.sendCommand(CMD_SHUTTER);
        BleAPI.device.processRequests();

        if (!camera.isRecording()) {
            logger.error("Camera should be recording after shutter command");
            return false;
        }

        if (camera.getStatus(ENCODING_DURATION) == null) {
            logger.error("Encoding duration should not be null while recording");
            return false;
        }

        if (BleAPI.device.hilightCount != 0) {
            logger.error("Wrong hilight count, expected 0, got " + BleAPI.device.hilightCount);
            result = false;
        }

        camera.sendCommand(CMD_HILIGHT);
        BleAPI.device.processRequests();

        if (BleAPI.device.hilightCount != 1) {
            logger.error("Wrong hilight count, expected 1, got " + BleAPI.device.hilightCount);
            result = false;
        }

        camera.sendCommand(CMD_HILIGHT);
        camera.sendCommand(CMD_HILIGHT);
        BleAPI.device.processRequests();

        if (BleAPI.device.hilightCount != 3) {
            logger.error("Wrong hilight count, expected 3, got " + BleAPI.device.hilightCount);
            result = false;
        }
        
        camera.sendCommand(CMD_SHUTTER);
        BleAPI.device.processRequests();

        if (camera.isRecording()) {
            logger.error("Camera should not be recording anymore");
            result = false;
        }

        return result;
    }

    (:test)
    function testPhotoMode(logger as Logger) as Boolean {
        var result = true;

        for (var k=0; k<testDeviceIds.size(); k+=1)
        { // start of testDevice loop

        TestInit.initDefaults();
        TestInit.initFake(testDeviceSpecs[k].invoke());
        var dlgt = TestInit.initConnection(testDeviceIds[k]);
        
        var camera = dlgt.queue[0][1] as Camera;
        camera.queryValues(REGISTER_STATUS, [PRESET_GRP, PHOTOS_TAKEN]b);
        BleAPI.device.processRequests();

        camera.sendCommand(CMD_LOAD_PGRP);
        BleAPI.device.processRequests();

        if (camera.getStatus(PRESET_GRP) != PGRP_PHOTO) {
            logDeviceError(logger, "Camera should be in photo mode", k);
            result = false;
        }

        var photosTaken = camera.getStatus(PHOTOS_TAKEN);
        if (photosTaken != 1234) {
            logDeviceError(logger, "There should be 1234 photos taken, got: " + photosTaken, k);
            result = false;
        }

        camera.sendCommand(CMD_SHUTTER);
        BleAPI.device.processRequests();

        if (camera.isRecording()) {
            logDeviceError(logger, "Camera is in photo mode, it should not be recording", k);
            result = false;
        }

        photosTaken = camera.getStatus(PHOTOS_TAKEN);
        if (photosTaken != 1235) {
            logDeviceError(logger, "There should be 1235 photos taken, got: " + photosTaken, k);
            result = false;
        }


        camera.sendCommand(CMD_SHUTTER);
        camera.sendCommand(CMD_SHUTTER);
        camera.sendCommand(CMD_SHUTTER);
        camera.sendCommand(CMD_SHUTTER);
        BleAPI.device.processRequests();

        photosTaken = camera.getStatus(PHOTOS_TAKEN);
        if (photosTaken != 1239) {
            logDeviceError(logger, "There should be 1239 photos taken, got: " + photosTaken, k);
            result = false;
        }

        } // end of testDevice loop

        return result;
    }


    (:test)
    function testTimelapseMultishotFallback(logger as Logger) as Boolean {
        var result = true;

        for (var k=0; k<testDeviceIds.size(); k+=1)
        { // start of testDevice loop

        TestInit.initDefaults();
        TestInit.initFake(testDeviceSpecs[k].invoke());

        var device = BleAPI.device as Communication.FakeGoProDevice;

        if (testDeviceIds[k] < GP_HERO8) {
            device.statuses.put(CAPTURE_MODE, MODE_MULTISHOT);
        } else {
            device.statuses.put(PRESET_GRP, PGRP_TIMELAPSE);
        }

        var dlgt = TestInit.initConnection(testDeviceIds[k]);

        var camera = dlgt.queue[0][1] as Camera;
        camera.queryValues(REGISTER_STATUS, [PRESET_GRP]b);
        BleAPI.device.processRequests();

        camera.sendCommand(CMD_LOAD_PGRP);
        BleAPI.device.processRequests();
        var mode = camera.getStatus(PRESET_GRP) as Number;

        if (mode != PGRP_VIDEO and mode != PGRP_PHOTO) {
            logDeviceError(logger, "Switching capture mode should have fallback to video or video: " \
                                    + mode, k);
            result = false;
        }
        
        camera.sendCommand(CMD_LOAD_PGRP);
        BleAPI.device.processRequests();
        var newMode = camera.getStatus(PRESET_GRP);

        if (newMode != mode ^ 1) {
            logDeviceError(logger, "Switching capture mode again should have switch between photo and video, prev: " \
                                    + mode + ", now: " + newMode, k);
            result = false;
        }

        } // end of testDevice loop

        return result;
    }


    (:test)
    function testRecordingCamera(logger as Logger) as Boolean {
        TestInit.initDefaults();
        TestInit.initFake(null);
        var dlgt = TestInit.initConnection(GP_HERO11M);
        
        var camera = dlgt.queue[0][1] as Camera;
        
        camera.queryValues(REGISTER_STATUS, [ENCODING]b);
        BleAPI.device.processRequests();

        TestInit.initStatuses.put(ENCODING, 1);
        TestInit.initStatuses.put(ENCODING_DURATION, 42);

        BleAPI.device.onSend([GPM.UUID_COMMAND_CHAR, [3, 1, 1, 1]b]);
        BleAPI.device.processRequests();

        if (!camera.isRecording()) {
            logger.error("Camera should already be recording, status: " + camera.getStatus(ENCODING));
            return false;
        }
        
        var recDuration = camera.getStatus(ENCODING_DURATION);
        if (recDuration != 42) {
            logger.error("Wrong encoding duration, expected 42, got: " + recDuration);
            return false;
        }

        camera.sendCommand(CMD_SHUTTER);
        BleAPI.device.processRequests();

        if (camera.isRecording()) {
            logger.error("Camera should not be recording anymore");
            return false;
        }

        return true;
    }

    
    (:test)
    function testLabelKnown(logger as Logger) as Boolean {
        var result = true;
        TestInit.initDefaults();
        TestInit.initSettings[PHOTO_LENS] = Settings.WIDE_27MP; 
        TestInit.initFake(null);
        var dlgt = TestInit.initConnection(GP_HERO11M);
        
        var ids = [
            RESOLUTION,
            RATIO,
            LENS,
            FRAMERATE,
            GPS,
            LED,
            FLICKER,
            HYPERSMOOTH,
        ];

        var camera = dlgt.queue[0][1] as Camera;
        camera.queryValues(REGISTER_SETTING, []b.addAll(ids));
        camera.queryValues(REGISTER_SETTING, [PHOTO_LENS]b);
        camera.queryValues(REGISTER_STATUS, [PRESET_GRP]b);
        BleAPI.device.processRequests();
        var label;

        var expected = ["4K", "16:9", Rez.Strings.Wide, "60 fps", "", Rez.Strings.On, "", Rez.Strings.Low];

        for (var i=0; i<ids.size(); i+=1) {
            label = camera.getSettingString(ids[i]);
            if (!label.equals(expected[i])) {
                logger.error("Wrong label, expected: " + expected[i] + ", got :" + label);
                result = false;
            }
        }

        label = camera.getDescription();
        if (!label.equals("4K@60 16:9")) {
            logger.error("Wrong description, expected '4K@60 16:9', got :" + label);
            result = false;
        }

        camera.sendCommand(CMD_LOAD_PGRP);
        BleAPI.device.processRequests();

        label = camera.getSettingString(PHOTO_LENS);
        if (!label.equals("27MP Wide")) {
            logger.error("Wrong label, expected: '27MP Wide', got :" + label);
            result = false;
        }

        label = camera.getDescription();
        if (!label.equals("27MP Wide")) {
            logger.error("Wrong description, expected '27MP Wide', got :" + label);
            result = false;
        }

        return result;
    }

    
    (:test)
    function testToggleSetting(logger as Logger) as Boolean {
        var result = true;
        TestInit.initDefaults();
        TestInit.initSettings.put(PROTUNE, 0);
        TestInit.initFake(null);
        var dlgt = TestInit.initConnection(GP_HERO11M);

        var device = BleAPI.device;
        var camera = dlgt.queue[0][1] as Camera;
        camera.queryValues(
            REGISTER_SETTING,
            [PROTUNE]b
        );
        camera.queryValues(
            GET_AVAILABLE,
            [PROTUNE, WHITE_BL]b
        );
        BleAPI.device.processRequests();

        if (camera.getSetting(PROTUNE) != 0) {
            logger.error("Protune should be 0 before toggle, got: " + camera.getSetting(PROTUNE));
            return false;
        }

        // settings with anything but 2 available values can't be toggled
        device.requests = [];
        camera.toggleSetting(WHITE_BL);
        if (device.requests.size() != 0) {
            logger.error("White balance has " + camera.getAvailableSettings(WHITE_BL).size() \
                + " available values, nothing should have been sent, got: " + device.requests);
            result = false;
        }

        device.requests = [];
        camera.toggleSetting(PROTUNE);
        if (!TestInit.haveSameData(device.requests[0] as Array,
            [GPM.UUID_SETTINGS_CHAR, [3, PROTUNE, 0x01, 1]b]))
        {
            logger.error("Protune should have been toggled to 1, got: " + camera.getSetting(PROTUNE) \
                + ", request: " + device.requests);
            result = false;
        }

        BleAPI.device.processRequests();

        device.requests = [];
        camera.toggleSetting(PROTUNE);
        if (!TestInit.haveSameData(device.requests[0] as Array,
            [GPM.UUID_SETTINGS_CHAR, [3, PROTUNE, 0x01, 0]b] as Array))
        {
            logger.error("Protune should have been toggled back to 0, got: " + camera.getSetting(PROTUNE) \
                + ", request: " + device.requests);
            result = false;
        }

        BleAPI.device.processRequests();

        return result;
    }


    (:test)
    function testToggleSettingOutOfAvailable(logger as Logger) as Boolean {
        // current setting isn't part of the available values: warn instead of
        // writing an out of bounds value
        TestInit.initDefaults();
        TestInit.initSettings.put(PROTUNE, 1);
        TestInit.initFake(null);
        var dlgt = TestInit.initConnection(GP_HERO11M);

        var camera = dlgt.queue[0][1] as Camera;
        camera.queryValues(REGISTER_SETTING, [PROTUNE]b);
        camera.queryValues(GET_AVAILABLE, [PROTUNE]b);
        BleAPI.device.processRequests();

        // 42 isn't in the available values, which are 0 and 1. The fake device
        // refuses out of range writes, so its state is changed directly.
        BleAPI.device.settings.put(PROTUNE, 42);
        camera.queryValues(REGISTER_SETTING, [PROTUNE]b);
        BleAPI.device.processRequests();

        if (camera.getSetting(PROTUNE) != 42) {
            logger.error("Protune should be 42 before toggle, got: " + camera.getSetting(PROTUNE));
            return false;
        }

        BleAPI.device.requests = [];
        camera.toggleSetting(PROTUNE);

        if (camera.getSetting(PROTUNE) != 42) {
            logger.error("Protune should not have been changed, got: " + camera.getSetting(PROTUNE));
            return false;
        }

        if (BleAPI.device.requests.size() != 0) {
            logger.error("Nothing should have been sent for a setting which isn't in the available values, got: " \
                + BleAPI.device.requests);
            return false;
        }

        BleAPI.device.processRequests();

        return true;
    }


    (:test)
    function testToggleBeeps(logger as Logger) as Boolean {
        var result = true;

        for (var k=0; k<testDeviceIds.size(); k+=1)
        { // start of testDevice loop

        TestInit.initDefaults();
        TestInit.initSettings.put(BEEPS, 70);
        TestInit.initFake(testDeviceSpecs[k].invoke());
        var dlgt = TestInit.initConnection(testDeviceIds[k]);

        var device = BleAPI.device as Communication.FakeGoProDevice;
        var camera = dlgt.queue[0][1] as Camera;
        var id = testDeviceIds[k] < GP_MAX2 ? BEEPS_OLD : BEEPS;

        device.requests = [];
        camera.queryValues(REGISTER_SETTING, [BEEPS]b);

        BleAPI.device.processRequests();

        if (camera.getSetting(BEEPS) != 70 or !camera.isEnabled(BEEPS)) {
            logDeviceError(logger, "Beeps should be 0 after registering it, got: "
                + camera.getSetting(BEEPS), k);
            result = false;
            continue;
        }

        device.requests = [];
        camera.toggleSetting(BEEPS);
        var expected = expectedSettingRequest(id, 0, k);

        if (device.requests.size() != 1
            or !device.requests[0][1].equals(expected))
        {
            logDeviceError(logger, "Wrong toggle beeps request, expected :"
                + expected + ", got: " + device.requests[0][1], k);
            result = false;
            continue;
        }

        BleAPI.device.processRequests();
        
        if (camera.getSetting(BEEPS) != 0 or camera.isEnabled(BEEPS)) {
            logDeviceError(logger, "Beeps should be set to 100, got: "
                + camera.getSetting(BEEPS), k);
            result = false;
            continue;
        }

        device.requests = [];
        camera.toggleSetting(BEEPS);
        expected = expectedSettingRequest(id, 100, k);

        if (device.requests.size() != 1
            or !device.requests[0][1].equals(expected))
        {
            logDeviceError(logger, "Wrong toggle beeps request, expected :"
                + expected + ", got: " + device.requests[0][1], k);
            result = false;
            continue;
        }

        BleAPI.device.processRequests();

        if (camera.getSetting(BEEPS) != 100 or !camera.isEnabled(BEEPS)) {
            logDeviceError(logger, "Beeps should have been disabled got: "
                + camera.getSetting(BEEPS), k);
            result = false;
            continue;
        }

        } // end of testDevice loop

        return result;
    }


    (:test)
    function testProtuneLabels(logger as Logger) as Boolean {
        var result = true;
        TestInit.initDefaults();
        TestInit.initFake(null);
        var dlgt = TestInit.initConnection(GP_HERO11M);

        var camera = dlgt.queue[0][1] as Camera;
        BleAPI.device.processRequests();

        var ids = [
            PROTUNE,
            PROTUNE,
            WHITE_BL,
            WHITE_BL,
            WHITE_BL,
            WHITE_BL,
            COLOR,
            COLOR,
            COLOR,
            COLOR,
            SHARPNESS,
            SHARPNESS,
            SHARPNESS,
            EV_COMP,
            EV_COMP,
            EV_COMP,
            ISO_MAX,
            ISO_MAX,
            ISO_MAX,
            ISO_MIN,
            ISO_MIN,
        ];
        var values = [
            1, 0,
            0, 4, 3, 8,
            Settings.COLOR_GOPRO, Settings.COLOR_FLAT,
            Settings.COLOR_NATURAL, Settings.COLOR_VIBRANT,
            Settings.SHARP_HIGH, Settings.SHARP_MEDIUM, Settings.SHARP_LOW,
            0, 4, 8,
            9, 0, 8,
            9, 8,
        ];
        var expected = [
            Rez.Strings.Enabled, Rez.Strings.Disabled,
            Rez.Strings.Auto, Rez.Strings.Native, "6500K", "2300K",
            Rez.Strings.GoPro, Rez.Strings.Flat, Rez.Strings.Natural, Rez.Strings.Vibrant,
            Rez.Strings.High, Rez.Strings.Medium, Rez.Strings.Low,
            "2.0", "0.0", "-2.0",
            Rez.Strings.Auto, "6400", "100",
            Rez.Strings.Auto, "100",
        ];

        for (var i=0; i<ids.size(); i+=1) {
            var label = camera.getLabel(ids[i], values[i]);
            if (!label.equals(expected[i])) {
                logger.error("Wrong label for setting id: " + ids[i] + ", value: " + values[i] \
                    + ", expected: " + expected[i] + ", got: " + label);
                result = false;
            }
        }

        return result;
    }


    (:test)
    function testLabelUnknown(logger as Logger) as Boolean {
        TestInit.initDefaults();
        
        TestInit.initSettings.put(RESOLUTION, 0xFF);
        TestInit.initSettings.put(LENS, 42);
        TestInit.initSettings.put(FRAMERATE, 220);
        TestInit.initSettings.put(GPS, 13);
        TestInit.initSettings.put(LED, 69);
        TestInit.initSettings.put(FLICKER, 78);
        TestInit.initSettings.put(HYPERSMOOTH, 26);
        TestInit.initSettings.put(PHOTO_LENS, 91);

        TestInit.initFake(null);
        var dlgt = TestInit.initConnection(GP_HERO11M);
        
        var camera = dlgt.queue[0][1] as Camera;
        camera.queryValues(REGISTER_STATUS, [PRESET_GRP]b);
        BleAPI.device.processRequests();
        var label;

        var ids = [
            RESOLUTION,
            RATIO,
            LENS,
            FRAMERATE,
            GPS,
            LED,
            FLICKER,
            HYPERSMOOTH,
            PHOTO_LENS,
        ];

        for (var i=0; i<ids.size(); i+=1) {
            label = camera.getSettingString(ids[i]);
            if (!label.equals("")) {
                logger.error("Wrong label, expected empty string, got :" + label);
                return false;
            }
        }

        label = camera.getDescription();
        if (!label.equals(". . .")) {
            logger.error("Expected placeholder description as '. . .' got :" + label);
            return false;
        }

        camera.sendCommand(CMD_LOAD_PGRP);
        BleAPI.device.processRequests();

        label = camera.getDescription();
        if (!label.equals("")) {
            logger.error("Expected empty placeholder description got :" + label);
            return false;
        }

        return true;
    }
}

} // end of module GoPro
