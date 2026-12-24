import AIThingCore
import SwiftUI

struct PhotosInterface: ThingInterface {
    let module: any ThingModule = PhotosThing()
}
