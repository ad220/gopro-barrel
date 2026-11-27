import Toybox.Lang;
import Toybox.System;
import Toybox.Communications;
import Toybox.StringUtil;

using Toybox.BluetoothLowEnergy as Ble;


module GoPro {

module Communication {

(:mobile)
class MobileDelegate extends CommDelegate {

    private var queue as Array<Object>;
    private var failCount = 0;

    public function initialize(timerCtrl as Helper.TimerPool.Controller) {
        CommDelegate.initialize(timerCtrl);
        queue = [];
    }

    public function connect(device as Ble.ScanResult?, dlgt as CameraDelegate) as Void {
        CommDelegate.connect(device, dlgt);
        Communications.registerForPhoneAppMessages(method(:onReceive) as Communications.PhoneMessageCallback);
        transmit(true);
    }

    protected function disconnect() as Void {
        if (connected) {
            transmit(false);
        }
        queue = [];
        Communications.registerForPhoneAppMessages(null);
        CommDelegate.disconnect();
    }

    protected function onPairingFailed() as Void {
        CommDelegate.onPairingFailed(0);
        disconnect();
    }

    public function onReceive(message as Communications.PhoneAppMessage) as Void {
        var data = message.data;
        if (data instanceof Boolean) {
            if (data) {
                onConnect(null);
            } else {
                onPairingFailed();
            }
            return;
        }

        // System.println("[DEBUG]     Received from mobile: " + data);
        if (data instanceof Array) {
            var uuid = data[0];
            data.remove(uuid);
            onMessage(uuid, []b.addAll(data));
        }
    }

    private function transmit(data as Object) {
        // System.println("[DEBUG]     Sending to mobile: "+data.toString());
        queue.add(data);
        if (queue.size() == 1) { processQueue(); }
    }

    public function send(
        type as GattRequestQueue.RequestType,
        uuid as GattProfileManager.GoProUuid,
        data as ByteArray
    ) as Void {
        var packet = [type, uuid];
        for (var i=0; i<data.size(); i++) { packet.add(data[i]); }
        transmit(packet);
    }

    public function processQueue() as Void {
        if (queue.size()>0) {
            if (failCount>3) {
                connected = false;
                disconnect();
                return;
            }
            failCount++;
            Communications.transmit(
                queue[0],
                {},
                new MobileConnection(
                    method(:onSent),
                    method(:processQueue)
                )
            );
        }
    }

    public function onSent() as Void {
        failCount = 0;
        queue.remove(queue[0]);
        processQueue();
    }
}

(:mobile)
class MobileConnection extends Communications.ConnectionListener {

    private var completeCallback as Method;
    private var errorCallback as Method;

    public function initialize(
        completeCallback as Method,
        errorCallback as Method
    ) {
        ConnectionListener.initialize();

        self.completeCallback = completeCallback;
        self.errorCallback = errorCallback;
    }

    public function onComplete() as Void {
        // System.println("[DEBUG]     Successfully sent message");
        timerCtrl.start(completeCallback, 1, false);
    }

    public function onError() {
        // System.println("[WARNING]   Error while sending message");
        errorCallback.invoke();
    }
}

} // end of module Communication

} // end of module GoPro
