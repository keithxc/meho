import SwiftUI
import WidgetKit

@main
struct MehoWidgetBundle: WidgetBundle {
    var body: some Widget {
        MehoDashboardWidget()
        if #available(iOS 18.0, *) {
            MehoVPNControlWidget()
            MehoProxyControlWidget()
            MehoTailnetControlWidget()
            MehoModeControlWidget()
        }
    }
}
