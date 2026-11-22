import WidgetKit
import SwiftUI

@main
struct PacewellWidgetBundle: WidgetBundle {
    var body: some Widget {
        PacewellWidget()
        PacewellWidgetLiveActivity()
    }
}
