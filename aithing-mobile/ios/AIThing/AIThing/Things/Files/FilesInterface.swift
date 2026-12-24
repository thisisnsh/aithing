import AIThingCore
import SwiftUI

struct FilesInterface: ThingInterface {
    let module: any ThingModule = FilesThing()
}
