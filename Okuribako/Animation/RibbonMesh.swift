import RealityKit
import simd

/// 帯の中心線から作る、形を毎フレーム変えられる網目。表と裏の両方を描く
@MainActor
final class RibbonMesh {
    private struct Vertex {
        var position: SIMD3<Float> = .zero
        var normal: SIMD3<Float> = .zero
    }

    let entity = ModelEntity()
    private let mesh: LowLevelMesh?
    private let width: Float

    init(width: Float, material: any RealityKit.Material) {
        self.width = width
        let rows = RibbonPath.samples
        var descriptor = LowLevelMesh.Descriptor()
        descriptor.vertexCapacity = rows * 4
        descriptor.indexCapacity = (rows - 1) * 12
        descriptor.vertexAttributes = [
            .init(semantic: .position, format: .float3, offset: MemoryLayout<Vertex>.offset(of: \.position)!),
            .init(semantic: .normal, format: .float3, offset: MemoryLayout<Vertex>.offset(of: \.normal)!),
        ]
        descriptor.vertexLayouts = [.init(bufferIndex: 0, bufferStride: MemoryLayout<Vertex>.stride)]
        mesh = try? LowLevelMesh(descriptor: descriptor)
        guard let mesh else { return }
        mesh.withUnsafeMutableIndices { buffer in
            let indices = buffer.bindMemory(to: UInt32.self)
            var next = 0
            for row in 0..<UInt32(rows - 1) {
                let a = row * 4, b = a + 4
                // 0・1 が表、2・3 が裏
                for index in [a, b, a + 1, a + 1, b, b + 1, a + 2, a + 3, b + 2, a + 3, b + 3, b + 2] {
                    indices[next] = index
                    next += 1
                }
            }
        }
        let reach: Float = 4
        mesh.parts.replaceAll([
            .init(indexCount: (rows - 1) * 12, topology: .triangle, bounds: BoundingBox(min: [-reach, -reach, -reach], max: [reach, reach, reach])),
        ])
        if let resource = try? MeshResource(from: mesh) { entity.model = ModelComponent(mesh: resource, materials: [material]) }
    }

    func update(_ strand: RibbonPath.Strand) {
        let points = strand.positions, half = width / 2, thickness: Float = 0.004
        mesh?.withUnsafeMutableBytes(bufferIndex: 0) { buffer in
            let vertices = buffer.bindMemory(to: Vertex.self)
            for row in points.indices {
                var along = points[min(row + 1, points.count - 1)] - points[max(row - 1, 0)]
                along = length(along) > 1e-5 ? normalize(along) : [0, 1, 0]
                var across = strand.across[row] - dot(strand.across[row], along) * along
                across = length(across) > 1e-4 ? normalize(across) : strand.across[row]
                let normal = cross(along, across)
                for (index, side) in [Float(-1), 1].enumerated() {
                    let edge = points[row] + across * half * side
                    vertices[row * 4 + index] = Vertex(position: edge + normal * thickness, normal: normal)
                    vertices[row * 4 + 2 + index] = Vertex(position: edge - normal * thickness, normal: -normal)
                }
            }
        }
    }
}
