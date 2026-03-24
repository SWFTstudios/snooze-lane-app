//
//  NotificationConstants.swift
//  SnoozeLane
//
//  Created by Elombe.Kisala on 8/31/24.
//

import Foundation
import MapKit
import SwiftUI

// Define custom notification names for better code management
extension Notification.Name {
    static let updateCircle = Notification.Name("updateCircle")
    static let didUpdateLocation = Notification.Name("didUpdateLocation")
    static let locationSelected = Notification.Name("locationSelected")
    static let alarmDistanceChanged = Notification.Name("alarmDistanceChanged")
    static let defaultAlarmRadiusChanged = Notification.Name("defaultAlarmRadiusChanged")
    static let centerOnUserLocation = Notification.Name("centerOnUserLocation")
    static let didClearMapElements = Notification.Name("didClearMapElements")
    static let tripCompleted = Notification.Name("tripCompleted")
    static let resetMapState = Notification.Name("resetMapState")
    static let clearMapOverlays = Notification.Name("clearMapOverlays")
    static let distanceUpdated = Notification.Name("distanceUpdated")
    static let fitMapToUserAndDestination = Notification.Name("fitMapToUserAndDestination")
    static let addDestinationAnnotation = Notification.Name("addDestinationAnnotation")
    static let unitsPreferenceChanged = Notification.Name("unitsPreferenceChanged")
    static let mapTypeChanged = Notification.Name("mapTypeChanged")
    static let trafficToggled = Notification.Name("trafficToggled")
    static let requestLocationPermission = Notification.Name("requestLocationPermission")
    static let resetMapOverlays = Notification.Name("resetMapOverlays")
    static let updateTrafficVisibility = Notification.Name("updateTrafficVisibility")
    static let subscriptionUpdated = Notification.Name("subscriptionUpdated")
    static let updateMapType = Notification.Name("updateMapType")
    static let updateMapStyle = Notification.Name("updateMapStyle")
}
