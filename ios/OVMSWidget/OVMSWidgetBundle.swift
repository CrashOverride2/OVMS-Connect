//
//  OVMSWidgetBundle.swift
//  OVMSWidget
//
//  Created by Carsten Schmiemann on 09.10.25.
//

import WidgetKit
import SwiftUI

/// Everything this extension offers the system. There is no Control Centre control.
@main
struct OVMSWidgetBundle: WidgetBundle {
    var body: some Widget {
        OVMSWidget()
    }
}
