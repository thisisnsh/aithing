import AIThingCore
import SwiftUI

struct PeopleInterface: ThingInterface {
    let module: any ThingModule = PeopleThing()
}
