import AIThingCore
import SwiftUI

struct MailInterface: ThingInterface {
    let module: any ThingModule = MailThing()
}
