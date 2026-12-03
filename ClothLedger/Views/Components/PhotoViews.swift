import SwiftUI
import UIKit

/// Square, lazily decoded photo thumbnail.
struct PhotoThumbnail: View {
    let id: UUID
    let data: Data
    var pixelSize: CGFloat = 240
    var cornerRadius: CGFloat = 8

    @State private var image: UIImage?

    var body: some View {
        Theme.input
            .overlay {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .transition(.opacity)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Theme.hairline, lineWidth: 1))
            .task(id: id) {
                if let hit = ThumbnailLoader.cached(id: id, pixelSize: pixelSize) {
                    image = hit
                } else {
                    let loaded = await ThumbnailLoader.load(id: id, data: data, pixelSize: pixelSize)
                    withAnimation(.easeOut(duration: 0.2)) { image = loaded }
                }
            }
            .accessibilityLabel("Photo")
    }
}

struct ViewerPhoto: Identifiable, Equatable {
    let id: UUID
    let data: Data
}

/// Full-screen, swipeable, pinch / double-tap zoomable photo viewer.
struct PhotoViewer: View {
    let photos: [ViewerPhoto]
    @State var selection: UUID
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()
            TabView(selection: $selection) {
                ForEach(photos) { photo in
                    ZoomablePhotoPage(photo: photo).tag(photo.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .always : .never))
            .ignoresSafeArea()

            HStack {
                if photos.count > 1, let index = photos.firstIndex(where: { $0.id == selection }) {
                    Text("\(index + 1) / \(photos.count)")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.text)
                        .padding(.horizontal, 12)
                        .frame(height: 36)
                        .background(.black.opacity(0.55), in: Capsule())
                }
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Theme.text)
                        .frame(width: 44, height: 44)
                        .background(.black.opacity(0.55), in: Circle())
                }
                .accessibilityLabel("Close")
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.top, 8)
        }
        .statusBarHidden()
    }
}

private struct ZoomablePhotoPage: View {
    let photo: ViewerPhoto
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                ZoomableImageView(image: image)
            } else {
                ProgressView().tint(Theme.brass)
            }
        }
        .task(id: photo.id) {
            let data = photo.data
            image = await Task.detached(priority: .userInitiated) {
                ImageProcessing.image(from: data, maxPixelSize: 2400)
            }.value
        }
    }
}

/// UIScrollView-backed zoom: pinch 1×–4×, double-tap toggles 2.5×.
private struct ZoomableImageView: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> ZoomScrollView { ZoomScrollView(image: image) }
    func updateUIView(_ uiView: ZoomScrollView, context: Context) {}
}

private final class ZoomScrollView: UIScrollView, UIScrollViewDelegate {
    private let imageView = UIImageView()

    init(image: UIImage) {
        super.init(frame: .zero)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 4
        bouncesZoom = true
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        backgroundColor = .clear
        imageView.image = image
        imageView.contentMode = .scaleAspectFit
        imageView.isAccessibilityElement = true
        imageView.accessibilityLabel = "Photo"
        addSubview(imageView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    override func layoutSubviews() {
        super.layoutSubviews()
        if zoomScale == minimumZoomScale {
            imageView.frame = bounds
            contentSize = bounds.size
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? { imageView }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        if zoomScale > minimumZoomScale {
            setZoomScale(minimumZoomScale, animated: true)
        } else {
            let point = gesture.location(in: imageView)
            let scale: CGFloat = 2.5
            let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
            zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                            width: size.width, height: size.height), animated: true)
        }
    }
}
