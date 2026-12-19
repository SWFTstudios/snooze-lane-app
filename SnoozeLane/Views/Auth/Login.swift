//
//  Login.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 3/29/24.
//

import SwiftUI

struct Login: View {
  @EnvironmentObject var loginViewModel: LoginViewModel
  @State private var isTermsAccepted = false
  @State private var showingCountryPicker = false

  var body: some View {

    ZStack {

      VStack {

        VStack {

          Label("Snoozelane", systemImage: "moon.stars.fill")
            .font(.title.bold()).foregroundStyle(Color.laneAccent)
          Text("Sign in with your phone").font(.title2.bold())
          Text("We’ll text you a six-digit code.")
            .font(.subheadline).foregroundStyle(.secondary).padding(.bottom, 8)

          VStack {

            // Mobile Number Field....
            HStack {

              VStack(alignment: .leading, spacing: 6) {

                Text("Enter Your Number")
                  .font(.caption)
                  .foregroundColor(.gray)

                HStack(spacing: 8) {
                  // Country Code Button
                  Button(action: {
                    showingCountryPicker = true
                  }) {
                    HStack(spacing: 4) {
                      Text(
                        "+\(loginViewModel.selectedCountryCode.isEmpty ? loginViewModel.getDetectedCountryCode() : loginViewModel.selectedCountryCode)"
                      )
                      .font(.title2)
                      .fontWeight(.bold)
                      .foregroundColor(Color.laneAccent)

                      Image(systemName: "chevron.down")
                        .font(.caption)
                        .foregroundColor(Color.laneAccent)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.laneAccent.opacity(0.1))
                    .cornerRadius(8)
                  }
                  .accessibilityIdentifier("countryPicker")
                  .accessibilityLabel("Choose country or region")
                  .overlay(
                    RoundedRectangle(cornerRadius: 8)
                      .stroke(Color.laneAccent.opacity(0.3), lineWidth: 1)
                  )

                  Text(loginViewModel.phNo)
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(Color.laneAccent)
                }
              }

              Spacer(minLength: 0)

              Button(action: loginViewModel.sendCode) {
                Image(systemName: "arrow.right").font(.headline)
                  .foregroundStyle(Color.laneInk).frame(width: 48, height: 48)
                  .background(Color.laneAccent, in: Circle())
              }
              .accessibilityLabel("Send verification code")
              .opacity(isTermsAccepted && !loginViewModel.phNo.isEmpty ? 1 : 0.45)
              .disabled(!isTermsAccepted || loginViewModel.phNo.isEmpty)
              .shadow(color: Color.white.opacity(0.1), radius: 5, x: 0, y: -5)
              .padding()

            }
            .padding(.horizontal, 10)

            // Checkbox for Terms of Service
            VStack {

              VStack(spacing: 0) {
                Text("I agree to the ")
                  .foregroundColor(.gray)
                HStack {
                  // You can create separate views for each link
                  Link(
                    "Terms of Service",
                    destination: URL(
                      string:
                        "https://snoozelane.webflow.io/terms-and-conditions"
                    )!
                  )
                  .foregroundColor(.white)

                  Text("and")
                    .foregroundColor(.gray)

                  Link(
                    "Privacy Policy.",
                    destination: URL(
                      string: "https://snoozelane.webflow.io/privacy-policy")!
                  )
                  .foregroundColor(.white)
                }

              }

              Button(action: {
                // Toggle the checkbox state
                self.isTermsAccepted.toggle()
              }) {
                // Display a checkmark if isTermsAccepted is true
                Image(
                  systemName: isTermsAccepted ? "checkmark.square.fill" : "square"
                )
                .foregroundColor(isTermsAccepted ? .green : .gray)
              }
              .font(.title2)
              .frame(minWidth: 44, minHeight: 44)
              .accessibilityLabel("Accept terms and privacy policy")
              .accessibilityValue(isTermsAccepted ? "Accepted" : "Not accepted")
            }
            .padding(.horizontal)
            .padding(.horizontal, 10)
          }
        }
        .frame(height: UIScreen.main.bounds.height / 1.8)
        //                .background(Color("5"))
        .cornerRadius(20)

        // Custom Number Pad....

        CustomNumberPad(value: $loginViewModel.phNo, isVerify: false)

      }
      .opalBackground()
      .overlay {
        if loginViewModel.error {
          AlertView(msg: loginViewModel.errorMsg, show: $loginViewModel.error)
        }
      }
    }
    .navigationDestination(isPresented: $loginViewModel.gotoVerify) {
      Verification(loginViewModel: loginViewModel)
    }
    .sheet(isPresented: $showingCountryPicker) {
      NavigationStack {
        ZStack {
          OpalBackgroundView()
          VStack {
            // Search bar
            HStack {
              ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 10)
                  .fill(Color("3"))
                  .shadow(color: Color("3").opacity(0.6), radius: 5, x: -3, y: -3)
                  .shadow(color: Color(.black).opacity(0.4), radius: 5, x: 3, y: 3)

                HStack {
                  if loginViewModel.searchText.isEmpty {
                    Image(systemName: "magnifyingglass")
                      .foregroundColor(Color("1"))
                      .padding(.leading, 15)
                  }

                  TextField("Search countries...", text: $loginViewModel.searchText)
                    .foregroundColor(.white)
                    .padding(.leading, loginViewModel.searchText.isEmpty ? 0 : 15)

                  if !loginViewModel.searchText.isEmpty {
                    Button(action: {
                      loginViewModel.searchText = ""
                    }) {
                      Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.white)
                    }
                    .padding(.trailing, 15)
                  }
                }
              }
              .frame(height: 50)
            }
            .padding(.horizontal)
            .padding(.top)

            // Countries list
            List {
              ForEach(loginViewModel.filteredCountries, id: \.self) { country in
                Button(action: {
                  loginViewModel.selectedCountryCode = country.code
                  showingCountryPicker = false
                }) {
                  HStack {
                    Text(country.flag)
                    Text(country.name)
                      .foregroundColor(.white)
                    Spacer()
                    Text("+\(country.code)")
                      .foregroundColor(.white.opacity(0.7))
                  }
                }
                .listRowBackground(Color.clear)
              }
            }
            .scrollContentBackground(.hidden)
          }
        }
        .navigationTitle("Country or region")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
          ToolbarItem(placement: .navigationBarLeading) {
            Button("Cancel") {
              showingCountryPicker = false
            }
          }
        }
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
      }
    }
  }
}
