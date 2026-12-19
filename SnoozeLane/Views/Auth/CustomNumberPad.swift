//
//  CustomNumberPad.swift
//  SnoozeLane
//
//  Created by Elombe Kisala on 3/29/24.
//

import SwiftUI

struct CustomNumberPad: View {
    @Binding var value: String
    var isVerify: Bool
    // Number Data.....
    var rows = ["1","2","3","4","5","6","7","8","9","","0","delete.left"]
    var body: some View {
        
        GeometryReader{reader in
            
            VStack{
                
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(),spacing: 20), count: 3),spacing: 15){
                    
                    ForEach(rows,id: \.self){value in
                        
                        Button(action: {buttonAction(value: value)}) {
                            
                            ZStack{
                                
                                if value == "delete.left"{
                                    
                                    Image(systemName: value)
                                        .font(.title)
                                        .foregroundColor(.white)
                                }
                                else{
                                    
                                    Text(value)
                                        .font(.title)
                                        .fontWeight(.bold)
                                        .foregroundColor(.white)
                                }
                            }
                            .frame(width: getWidth(frame: reader.frame(in: .global)), height: getHeight(frame: reader.frame(in: .global)))
                            .background(value.isEmpty ? Color.clear : Color.laneSurface,
                                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        // disabling button for empty action...
                        .disabled(value.isEmpty)
                        .accessibilityHidden(value.isEmpty)
                        .accessibilityLabel(value == "delete.left" ? "Delete digit" : value)
                    }
                }
            }
        }
        .padding()
    }
    
    // getting height and width for dynamic sizing....
    
    func getWidth(frame: CGRect)->CGFloat{
        
        let width = frame.width
        
        let actualWidth = width - 40
        
        return actualWidth / 3
    }
    
    func getHeight(frame: CGRect)->CGFloat{
        
        let height = frame.height
        
        let actualHeight = height - 40
        
        return actualHeight / 4
    }
    
    func buttonAction(value: String){
        
        if value == "delete.left" && self.value != ""{
            self.value.removeLast()
        }
        
        if value != "delete.left"{
            
            if isVerify{
                
                if self.value.count < 6{
                    self.value.append(value)
                }
            }
            else{
                self.value.append(value)
            }
        }
    }
}
