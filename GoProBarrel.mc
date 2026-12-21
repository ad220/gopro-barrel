import Toybox.Application;
import Toybox.WatchUi;

class GoProBarrel extends Application.AppBase {

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        return [new WatchUi.View()];
    }
}
