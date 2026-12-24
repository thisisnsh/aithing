import AIThingCore
import SwiftUI

struct CalendarInterface: ThingInterface {
    let module: any ThingModule = CalendarThing()
}
