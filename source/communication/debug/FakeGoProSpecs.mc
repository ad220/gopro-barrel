import Toybox.Lang;

module GoPro {

module Communication {

(:debug)
module FakeGoProSpecs {

    typedef SpecsMap as Dictionary<Number, Dictionary<Number, ByteArray>>;

    typedef ISpecs as interface {
        var cameraId                as Number;
        var availableSettingsMap    as SpecsMap;
        var availableFlicker        as ByteArray;
        var availableHypersmooth    as ByteArray;
        var availableLed            as ByteArray;
        var availableGps            as ByteArray;
        var availableBeeps          as ByteArray;
        var availablePhotoLens      as ByteArray;
        var availableProtune        as ByteArray;
        var availableWhiteBl        as ByteArray;
        var availableColor          as ByteArray;
        var availableSharpness      as ByteArray;
        var availableEvComp         as ByteArray;
        var availableIsoMax         as ByteArray;
        var availableIsoMin         as ByteArray;
    };

    function getSpecsH11M()     as ISpecs { return new SpecsH11Mini(); }
    function getSpecsM1Pro()    as ISpecs { return new SpecsMission1Pro(); }
    function getSpecsH5S()      as ISpecs { return new SpecsH5Session(); }
    function getSpecsMax()      as ISpecs { return new SpecsMax(); }
    function getSpecsMax2()     as ISpecs { return new SpecsMax2(); }

    class SpecsH11Mini {
        const cameraId = GP_HERO11M as Number;

        const availableSettingsMap = {
            26  => {
                Settings.WIDE        => [8,9]b,
            },
            27  => {
                Settings.WIDE        => [8,9,10]b,
                Settings.LINEAR      => [8,9,10]b,
                Settings.LINEARLOCK  => [8,9,10]b,
            },
            100 => {
                Settings.HYPERVIEW   => [8,9,10]b,
                Settings.SUPERVIEW   => [5,6,8,9,10]b,
                Settings.WIDE        => [5,6,8,9,10]b,
                Settings.LINEAR      => [5,6,8,9,10]b,
                Settings.LINEARLOCK  => [8,9,10]b,
                Settings.LINEARLEVEL => [5,6]b,
            },
            28  => {
                Settings.WIDE        => [5,6,8,9]b,
            },
            18  => {
                Settings.WIDE        => [5,6,8,9,10]b,
                Settings.LINEAR      => [5,6,8,9,10]b,
                Settings.LINEARLOCK  => [5,6,8,9,10]b,
            },
            1   => {
                Settings.HYPERVIEW   => [5,6]b,
                Settings.SUPERVIEW   => [1,2,5,6,8,9,10]b,
                Settings.WIDE        => [8,1,10,9,5,2,6]b,
                Settings.LINEAR      => [1,2,5,6,8,9,10]b,
                Settings.LINEARLOCK  => [5,6,8,9,10]b,
                Settings.LINEARLEVEL => [1,2]b,
            },
            6   => {
                Settings.WIDE        => [1,2,5,6]b,
                Settings.LINEAR      => [1,2,5,6]b,
                Settings.LINEARLOCK  => [1,2,5,6]b,
            },
            4   => {
                Settings.SUPERVIEW   => [1,2,5,6]b,
                Settings.WIDE        => [0,1,2,5,6,13]b,
                Settings.LINEAR      => [0,1,2,5,6,13]b,
                Settings.LINEARLOCK  => [1,2,5,6]b,
                Settings.LINEARLEVEL => [0,13]b,
            },
            9   => {
                Settings.SUPERVIEW   => [1,2,5,6,8,9,10]b,
                Settings.WIDE        => [0,1,2,5,6,8,9,10,13]b,
                Settings.LINEAR      => [0,1,2,5,6,8,9,10,13]b,
                Settings.LINEARLOCK  => [1,2,5,6,8,9,10]b,
                Settings.LINEARLEVEL => [0,13]b,
            },
            // 36  => {
            //    Settings. WIDE        => [8,9]b,
            // },
            // 37  => {
            //     Settings.WIDE        => [8,9]b,
            // },
            // 39  => {
            //     Settings.WIDE        => [8,9]b,
            // },
            // 109 => {
            //     Settings.WIDE        => [8,9]b,
            // },
        } as SpecsMap;

        const availableFlicker = [
            Settings.HZ50,
            Settings.HZ60
        ]b;

        const availableLed = [
            Settings.LED_ON,
            Settings.LED_OFF,
            // Settings.LED_ALL_ON,
            // Settings.LED_ALL_OFF,
            // Settings.LED_BACK_ONLY,
        ]b;

        const availableHypersmooth = [
            Settings.HS_OFF,
            Settings.HS_LOW,
            Settings.HS_BOOST,
            Settings.HS_AUTO_BOOST,
        ]b;

        const availableGps = []b;
        const availableBeeps = [0, 70, 100]b;

        const availablePhotoLens = []b;

        const availableProtune = [0, 1]b;
        const availableWhiteBl = [0,2,3,4,5,7,8,9,10,11,12]b;
        const availableColor = [Settings.COLOR_VIBRANT, Settings.COLOR_NATURAL, Settings.COLOR_FLAT]b;
        const availableSharpness = [Settings.SHARP_HIGH, Settings.SHARP_MEDIUM, Settings.SHARP_LOW]b;
        const availableEvComp = [0,1,2,3,4,5,6,7,8]b;
        const availableIsoMax = [0,1,2,3,4,7,8,9]b;
        const availableIsoMin = [0,1,2,3,4,7,8,9]b;
    }

    // shortcut: video settings map is borrowed from H11M, MAX only resolutions / lens
    // combos are not modelled, add them if a test needs MAX specific res / lens behavior
    class SpecsMax extends SpecsH11Mini {
        const cameraId = GP_MAX as Number;
        function initialize() { SpecsH11Mini.initialize(); }
    }

    class SpecsMax2 extends SpecsMax {
        const cameraId = GP_MAX2 as Number;
        function initialize() { SpecsMax.initialize(); }
    }

    class SpecsMission1Pro {
        const cameraId = GP_MISSION1PRO as Number;

        const availableSettingsMap = {
            40  => {
                Settings.WIDE        => [8,9,10]b,
                Settings.LINEAR      => [8,9,10]b,
                Settings.LINEARLOCK  => [8,9,10]b,
            },
            31  => {
                Settings.SUPERVIEW   => [5,6,8,9,10]b,
                Settings.WIDE        => [5,6,8,9,10]b,
                Settings.LINEAR      => [8,9,10]b,
                Settings.LINEARLOCK  => [8,9,10]b,
            },
            109 => {
                Settings.WIDE        => [8,9]b,
                Settings.LINEAR      => [8,9]b,
            },
            112 => {
                Settings.WIDE        => [1,2,5,6,8,9,10]b,
                Settings.LINEAR      => [1,2,5,6,8,9,10]b,
                Settings.LINEARLOCK  => [1,2,5,6,8,9,10]b,
            },
            1   => {
                Settings.SUPERVIEW   => [1,2,5,6,8,9,10]b,
                Settings.WIDE        => [0,13,1,2,5,6,8,9,10]b,
                Settings.LINEAR      => [0,13,1,2,5,6,8,9,10]b,
                Settings.LINEARLOCK  => [1,2,5,6,8,9,10]b,
            },
            110 => {
                Settings.WIDE        => [5,6,8,9,10]b,
                Settings.LINEAR      => [5,6,8,9,10]b,
            },
            44  => {
                Settings.WIDE        => [18,15,0,13,1,2,5,6,8,9,10]b,
                Settings.LINEAR      => [18,15,0,13,1,2,5,6,8,9,10]b,
                Settings.LINEARLOCK  => [18,15,0,13,1,2,5,6,8,9,10]b,
            },
            9   => {
                Settings.SUPERVIEW   => [18,15,0,13,1,2,5,6,8,9,10]b,
                Settings.WIDE        => [18,15,0,13,1,2,5,6,8,9,10]b,
                Settings.LINEAR      => [18,15,0,13,1,2,5,6,8,9,10]b,
                Settings.LINEARLOCK  => [18,15,0,13,1,2,5,6,8,9,10]b,
            },
        } as SpecsMap;

        const availableFlicker = [
            Settings.NTSC,
            Settings.PAL,
        ]b;

        const availableLed = [
            Settings.LED_ALL_ON,
            Settings.LED_BACK_ONLY,
        ]b;

        const availableHypersmooth = [
            Settings.HS_OFF,
            Settings.HS_LOW,
            Settings.HS_AUTO_BOOST,
        ]b;

        const availableBeeps = [0, 70, 100]b;
        const availableGps = [0, 1]b;
        const availablePhotoLens = [
            Settings.WIDE_FULL,
            Settings.LINEAR_FULL,
        ]b;

        const availableProtune = [0, 1]b;
        const availableWhiteBl = [0,2,3,4,5,7,8,9,10,11,12]b;
        const availableColor = [Settings.COLOR_VIBRANT, Settings.COLOR_NATURAL, Settings.COLOR_FLAT]b;
        const availableSharpness = [Settings.SHARP_HIGH, Settings.SHARP_MEDIUM, Settings.SHARP_LOW]b;
        const availableEvComp = [0,1,2,3,4,5,6,7,8]b;
        const availableIsoMax = [0,1,2,3,4,7,8,9]b;
        const availableIsoMin = [0,1,2,3,4,7,8,9]b;
    }

    class SpecsH5Session {
        const cameraId = GP_HERO5S as Number;

        const availableSettingsMap = {
            1   => {
                Settings.WIDE        => [8,9]b,
            },
            4   => {
                Settings.WIDE        => [8,9,10]b,
                Settings.MEDIUM      => [7,8,9,10]b,
                Settings.LINEAR      => [8,9,10]b,
            },
            5   => {
                Settings.SUPERVIEW   => [8,9,10]b,
            },
            6   => {
                Settings.WIDE        => [8,9]b,
            },
            7   => {
                Settings.WIDE        => [5,6,7,8,9,10]b,
            },
            8   => {
                Settings.SUPERVIEW   => [5,6,8,9,10]b,
            },
            9   => {
                Settings.WIDE        => [3,5,6,8,9,10]b,
                Settings.MEDIUM      => [8,9,10]b,
                Settings.LINEAR      => [5,6,8,9,10]b,
                Settings.NARROW      => [8,9,10]b,
            },
            10  => {
                Settings.WIDE        => [2,5,6,8,9]b,
            },
            11  => {
                Settings.SUPERVIEW   => [5,6,8,9]b,
            },
            12  => {
                Settings.WIDE        => [1,2,5,6,8,9]b,
                Settings.MEDIUM      => [5,6,8,9]b,
            },
        } as SpecsMap;

        const availableFlicker = [
            Settings.NTSC,
            Settings.PAL,
        ]b;

        const availableLed = [
            Settings.LED_OFF,
            Settings.LED_FROFF,
            Settings.LED_ON,
        ]b;

        const availableHypersmooth = [
            Settings.HS_OFF,
            Settings.HS_LOW,
        ]b;

        const availableBeeps = [0, 1, 2]b;
        const availableGps = [0, 1]b;
        const availablePhotoLens = [
            Settings.WIDE_5MP,
            Settings.WIDE_7MP,
            Settings.MEDIUM_7MP,
        ]b;

        const availableProtune = []b;
        const availableWhiteBl = []b;
        const availableColor = []b;
        const availableSharpness = []b;
        const availableEvComp = []b;
        const availableIsoMax = []b;
        const availableIsoMin = []b;
    }

    class SpecsUnknown {
        const cameraId = GP_UNKNOWN as Number;

        const availableSettingsMap    = {
            42  => {
                220     => [20,21,22,28]b,
                221     => [5,6,8,9,10]b,
                222     => [1,5,8]b,
                223     => [2]b,
            },
            69  => {
                72                  => [70,71]b,
                Settings.LINEAR     => [3,6,7]b,
                99                  => [12,46]b,
            },
            27  => {
                50      => [28,230]b,
            }
        } as SpecsMap;
        const availableFlicker        = [10, 210]b;
        const availableHypersmooth    = [52, 63]b;
        const availableLed            = [7, 8]b;
        const availableGps            = [9, 10]b;
        const availableBeeps          = [200, 250]b;
        const availablePhotoLens      = [78, 91]b;

        const availableProtune = []b;
        const availableWhiteBl = []b;
        const availableColor = []b;
        const availableSharpness = []b;
        const availableEvComp = []b;
        const availableIsoMax = []b;
        const availableIsoMin = []b;
    }

    class SpecsEmpty {
        const cameraId                = GP_UNKNOWN as Number;
        const availableSettingsMap    = {} as SpecsMap;
        const availableFlicker        = []b;
        const availableHypersmooth    = []b;
        const availableLed            = []b;
        const availableGps            = []b;
        const availablePhotoLens      = []b;
    }
}

} // end of module Communication

} // end of module GoPro
