import Toybox.Lang;
import Helper.TimerPool;

using Toybox.BluetoothLowEnergy as Ble;
using GoPro.Communication.GattProfileManager as GPM;
using GoPro.ErrorManager as EM;

module GoPro {

module Communication {

class CommDelegate {
    (:initialized) protected var gopro as WeakReference<Camera>;
    (:initialized) protected var goproDlgt as CameraDelegate;

    protected var connected as Boolean;
    protected var goproId as Number?;
    protected var timerCtrl as TimerPool.Controller;
    private var needsSetup as Boolean;
    private var pairingTimer as TimerPool.Callback?;

    public function initialize(timerCtrl as TimerPool.Controller) {
        connected = false;
        needsSetup = false;
        self.timerCtrl = timerCtrl;
    }

    public function setNeedsSetup(value as Boolean) as Void {
        needsSetup = value;
    }

    public function connect(device as Ble.ScanResult?, dlgt as CameraDelegate) as Void {
        pairingTimer = timerCtrl.start(method(:onPairingTimeout), 10000, false);
        goproDlgt = dlgt;

        // Specific behavior must be implemented by subclasses
    }

    public function isConnected() as Boolean{
        return connected;
    }

    public function isPairing() as Boolean {
        return pairingTimer != null;
    }

    protected function onConnect(device as Ble.Device?) as Void {
        connected = true;

        if (pairingTimer != null) {
            pairingTimer.stop();
        }
        pairingTimer = null;

        if (goproId == null) {
            goproId = 0;
            EM.raise(EM.ERR_NULL, 9, :WarningErr);
        }

        var cam = new Camera(self, goproId as Number);
        self.gopro = cam.weak();

        if (needsSetup) {
            needsSetup = false;
            send(
                GattRequestQueue.WRITE_CHARACTERISTIC,
                GPM.UUID_NETWORK_CHAR,
                Decoder.PAIRING_FINISH
            );
        }

        cam.getDecoder().enableNotifications(self);
        goproDlgt.onConnect(cam);

        // TODO(grc)
        // var pushView = app.viewController.method(app.fromGlance ? :switchTo : :push);
        // pushView.invoke(new RemoteView(), new RemoteDelegate(), WatchUi.SLIDE_LEFT);
        // app.gopro.registerSettings();
    }

    public function disconnect() as Void {
        if (connected) {
            connected = false;
            
            // if (gopro.stillAlive()) {
            //     gopro.get().stopProgressTimer();
            // }

            goproDlgt.onDisconnect();

            // TODO(grc)
            // Will trigger System.exit if started fromGlance, always call in last.
            // app.viewController.returnHome(Rez.Strings.Disconnected, NotifView.NOTIF_INFO);
            // app.gopro = Helper.createNullObject() as Camera;
        }
    }

    public function onPairingTimeout() as Void {
        onPairingFailed(EM.SUB_BLE_TO | 0x01);
    }

    public function onPairingFailed(errCode as Number) as Void {
        if (!connected) {
            if (pairingTimer != null) {
                pairingTimer.stop();
                pairingTimer = null;
            }
            needsSetup = false;

            if (goproId == null) { goproId = 0; }

            goproDlgt.onPairingFailed();
            EM.raise(EM.ERR_COMM + goproId as Number << 24, errCode, :ConnectErr);
        } else {
            EM.raise(EM.ERR_COMM, EM.SUB_BLE_CONN | 0x0F, :WarningErr);
        }
    }

    public function send(
        type as GattRequestQueue.RequestType,
        uuid as GattProfileManager.GoProUuid,
        data as ByteArray
    ) as Void {
        // Must be implemented by subclasses
    }

    (:inline)
    protected function onMessage(charId as GPM.GoProUuid, msg as ByteArray) as Void {
        var cam = gopro.get();
        if (cam == null) { EM.raise(EM.ERR_NULL, 3, :CriticalErr); return; }
        cam.getDecoder().decodeMessage(charId, msg, cam);
    }

    public function getTimer() as TimerPool.Controller {
        return timerCtrl;
    }
}

} // end of module Communication

} // end of module GoPro
