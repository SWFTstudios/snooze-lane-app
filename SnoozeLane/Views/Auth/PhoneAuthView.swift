//
//  PhoneAuthView.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 3/26/24.
//

import Firebase
import FirebaseAuth
import SwiftUI

struct PhoneAuthView: View {
    @State private var phoneNumber = ""
    @State private var verificationID: String?
    @State private var verificationCode = ""

    var body: some View {
        VStack(spacing: 18) {
            Text("Phone sign-in").font(.title.bold())
            TextField("Phone number with country code", text: $phoneNumber)
                .textContentType(.telephoneNumber).keyboardType(.phonePad).opalCard()
            Button("Send verification code", action: sendVerificationCode)
                .buttonStyle(OpalButtonStyle()).disabled(phoneNumber.isEmpty)
            if verificationID != nil {
                TextField("Six-digit code", text: $verificationCode)
                    .textContentType(.oneTimeCode).keyboardType(.numberPad).opalCard()
                Button("Verify and sign in", action: verifyAndSignIn)
                    .buttonStyle(OpalButtonStyle()).disabled(verificationCode.count != 6)
            }
        }.padding().opalBackground()
    }

    private func sendVerificationCode() {
        PhoneAuthProvider.provider().verifyPhoneNumber(phoneNumber, uiDelegate: nil) {
            verificationID, error in
            if let error = error {
                print("Error sending verification code: \(error.localizedDescription)")
                return
            }
            self.verificationID = verificationID
            // Update UI to show verification code text field
        }
    }

    private func verifyAndSignIn() {
        guard let verificationID = verificationID else { return }

        let credential = PhoneAuthProvider.provider().credential(
            withVerificationID: verificationID,
            verificationCode: verificationCode
        )

        Auth.auth().signIn(with: credential) { authResult, error in
            if let error = error {
                print("Error signing in: \(error.localizedDescription)")
                return
            }
            // User is signed in
            // Navigate to the next part of your app
        }
    }
}

#Preview {
    PhoneAuthView()
}
