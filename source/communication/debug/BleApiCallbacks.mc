import Toybox.System;
import Toybox.Lang;

using Toybox.BluetoothLowEnergy as Ble;
using GoPro.Communication.BleApiWrapper as BleAPI;

module GoPro {

module Communication {

(:bluetooth :debug)
class BleApiCallbacks extends Ble.BleDelegate {

    var delegate as BluetoothDelegate;

    public function initialize(delegate as BluetoothDelegate) {
        BleDelegate.initialize();

        self.delegate = delegate;
    }
}

} // end of module Communication

} // end of module GoPro
