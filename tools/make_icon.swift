// Dessine l'icône de l'app (1024 × 1024, sans transparence).
// Usage : swift tools/make_icon.swift Garago/Resources/Assets.xcassets/AppIcon.appiconset/icone.png
import AppKit

let size = 1024
// Contexte sans canal alpha : l'App Store refuse les icônes transparentes.
let cg = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                   bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
// Repère en haut à gauche, comme à l'écran.
cg.translateBy(x: 0, y: CGFloat(size))
cg.scaleBy(x: 1, y: -1)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

// Fond : dégradé bleu pétrole.
let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [color(0x052F33), color(0x096A70), color(0x1C9498)] as CFArray, locations: [0, 0.55, 1])!
cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 1024, y: 1024), options: [])
cg.drawRadialGradient(CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [color(0xFFFFFF, 0.20), color(0xFFFFFF, 0)] as CFArray, locations: [0, 1])!,
                      startCenter: CGPoint(x: 820, y: 140), startRadius: 0, endCenter: CGPoint(x: 820, y: 140), endRadius: 620, options: [])

// Carnet : une couverture claire avec son dos.
let book = CGRect(x: 226, y: 170, width: 572, height: 684)
cg.setShadow(offset: CGSize(width: 0, height: 26), blur: 50, color: color(0x021A1C, 0.45))
cg.addPath(CGPath(roundedRect: book, cornerWidth: 70, cornerHeight: 70, transform: nil))
cg.setFillColor(color(0xFFFFFF))
cg.fillPath()
cg.setShadow(offset: .zero, blur: 0, color: nil)
cg.saveGState()
cg.addPath(CGPath(roundedRect: book, cornerWidth: 70, cornerHeight: 70, transform: nil))
cg.clip()
cg.setFillColor(color(0xCFE6E8))
cg.fill(CGRect(x: book.minX, y: book.minY, width: 96, height: book.height))
cg.restoreGState()

// Compteur : un arc et son aiguille.
let center = CGPoint(x: 560, y: 520)
cg.setLineCap(.round)
cg.setLineWidth(52)
cg.setStrokeColor(color(0x096A70))
cg.addArc(center: center, radius: 172, startAngle: .pi * 0.92, endAngle: .pi * 2.08, clockwise: false)
cg.strokePath()
cg.setStrokeColor(color(0xF2A93B))
cg.setLineWidth(40)
let angle: CGFloat = -.pi * 0.30
cg.move(to: center)
cg.addLine(to: CGPoint(x: center.x + cos(angle) * 128, y: center.y + sin(angle) * 128))
cg.strokePath()
cg.setFillColor(color(0x063F44))
cg.fillEllipse(in: CGRect(x: center.x - 34, y: center.y - 34, width: 68, height: 68))

// Deux lignes d'écriture sous le compteur.
cg.setFillColor(color(0xA9CFD3))
cg.addPath(CGPath(roundedRect: CGRect(x: 386, y: 660, width: 348, height: 34), cornerWidth: 17, cornerHeight: 17, transform: nil))
cg.addPath(CGPath(roundedRect: CGRect(x: 386, y: 730, width: 230, height: 34), cornerWidth: 17, cornerHeight: 17, transform: nil))
cg.fillPath()

import ImageIO
import UniformTypeIdentifiers

let destination = CGImageDestinationCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(destination, cg.makeImage()!, nil)
guard CGImageDestinationFinalize(destination) else { exit(1) }
