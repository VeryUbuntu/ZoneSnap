#!/usr/bin/env swift
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output-icns-file>\n", stderr)
    exit(1)
}

let outputURL = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)

func renderPNGData(pixelSize: Int) -> Data? {
    let size = CGFloat(pixelSize)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue

    guard let cg = CGContext(
        data: nil,
        width: pixelSize,
        height: pixelSize,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    ) else {
        return nil
    }

    cg.setShouldAntialias(true)
    cg.setAllowsAntialiasing(true)

    // Squircle-like rounded app icon background with deep indigo-to-blue gradient
    let margin = size * 0.08
    let bgRect = CGRect(x: margin, y: margin, width: size - margin * 2, height: size - margin * 2)
    let corner = bgRect.width * 0.22
    let bgPath = CGPath(roundedRect: bgRect, cornerWidth: corner, cornerHeight: corner, transform: nil)

    cg.saveGState()
    cg.addPath(bgPath)
    cg.clip()

    let colors = [
        CGColor(red: 0.10, green: 0.15, blue: 0.34, alpha: 1.0),
        CGColor(red: 0.14, green: 0.46, blue: 0.94, alpha: 1.0)
    ] as CFArray
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0]) {
        cg.drawLinearGradient(
            gradient,
            start: CGPoint(x: 0, y: 0),
            end: CGPoint(x: size, y: size),
            options: []
        )
    }
    cg.restoreGState()

    // Subtle inner highlight border
    cg.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.28))
    cg.setLineWidth(max(1, size * 0.015))
    cg.addPath(bgPath)
    cg.strokePath()

    // FancyZones-inspired 3-zone grid inside the icon
    let pad = size * 0.20
    let gap = size * 0.045
    let inner = CGRect(x: pad, y: pad, width: size - pad * 2, height: size - pad * 2)
    let leftW = (inner.width - gap) * 0.56
    let rightW = inner.width - gap - leftW
    let halfH = (inner.height - gap) * 0.5
    let tileCorner = size * 0.055

    let leftTile = CGRect(x: inner.minX, y: inner.minY, width: leftW, height: inner.height)
    let bottomRightTile = CGRect(x: inner.minX + leftW + gap, y: inner.minY, width: rightW, height: halfH)
    let topRightTile = CGRect(x: inner.minX + leftW + gap, y: inner.minY + halfH + gap, width: rightW, height: halfH)

    // Left primary tile (bright white)
    let leftPath = CGPath(roundedRect: leftTile, cornerWidth: tileCorner, cornerHeight: tileCorner, transform: nil)
    cg.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.95))
    cg.addPath(leftPath)
    cg.fillPath()

    // Top-right tile (soft cyan)
    let trPath = CGPath(roundedRect: topRightTile, cornerWidth: tileCorner, cornerHeight: tileCorner, transform: nil)
    cg.setFillColor(CGColor(red: 0.58, green: 0.88, blue: 1.0, alpha: 0.88))
    cg.addPath(trPath)
    cg.fillPath()

    // Bottom-right tile (reserved empty slot style)
    let brPath = CGPath(roundedRect: bottomRightTile, cornerWidth: tileCorner, cornerHeight: tileCorner, transform: nil)
    cg.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.24))
    cg.addPath(brPath)
    cg.fillPath()
    cg.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.88))
    cg.setLineWidth(max(1, size * 0.018))
    cg.addPath(brPath)
    cg.strokePath()

    guard let image = cg.makeImage() else { return nil }
    let mutableData = NSMutableData()
    guard let dest = CGImageDestinationCreateWithData(
        mutableData as CFMutableData,
        UTType.png.identifier as CFString,
        1,
        nil
    ) else { return nil }
    CGImageDestinationAddImage(dest, image, nil)
    guard CGImageDestinationFinalize(dest) else { return nil }
    return mutableData as Data
}

func appendUInt32BE(_ value: UInt32, to data: inout Data) {
    var big = value.bigEndian
    withUnsafeBytes(of: &big) { data.append(contentsOf: $0) }
}

// Standard macOS PNG-backed ICNS chunks
let chunks: [(fourCC: String, size: Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("ic11", 32),
    ("icp6", 64),
    ("ic12", 64),
    ("ic07", 128),
    ("ic08", 256),
    ("ic13", 256),
    ("ic09", 512),
    ("ic14", 512),
    ("ic10", 1024)
]

var pngCache: [Int: Data] = [:]
var body = Data()

for entry in chunks {
    let pngData: Data
    if let cached = pngCache[entry.size] {
        pngData = cached
    } else if let rendered = renderPNGData(pixelSize: entry.size) {
        pngCache[entry.size] = rendered
        pngData = rendered
    } else {
        continue
    }

    body.append(contentsOf: entry.fourCC.utf8)
    appendUInt32BE(UInt32(8 + pngData.count), to: &body)
    body.append(pngData)
}

var icns = Data()
icns.append(contentsOf: "icns".utf8)
appendUInt32BE(UInt32(8 + body.count), to: &icns)
icns.append(body)

try icns.write(to: outputURL, options: [.atomic])
