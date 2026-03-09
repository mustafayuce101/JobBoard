import SwiftUI
import PhotosUI
import MapKit

// ----------------------------------------------------------------------------
// Create job: text fields + PhotosPicker (1-5) + map pin + radius slider.
// Flow: pick images -> upload to /api/jobs/media (get keys) -> POST /api/jobs.
// ----------------------------------------------------------------------------

@MainActor
@Observable
final class CreateJobModel {
    var title = ""
    var description = ""
    var category = ""
    var priceText = ""
    var currency = "USD"

    var radiusMeters: Double = Double(AppConfig.defaultRadiusMeters)
    var pickedCoordinate: CLLocationCoordinate2D?

    // Images picked from the library but not yet uploaded.
    var pickedImages: [PickedImage] = []

    var submitting = false
    var error: String?

    var canSubmit: Bool {
        !title.trimmingCharacters(in: .whitespaces).isEmpty
            && Decimal(string: priceText) != nil
            && pickedCoordinate != nil
            && !submitting
    }

    /// Loads selected PhotosPicker items into transferable JPEG data.
    func ingest(items: [PhotosPickerItem]) async {
        var out: [PickedImage] = []
        for item in items.prefix(5) {
            // Prefer raw data; transcode to JPEG if we get something exotic.
            if let data = try? await item.loadTransferable(type: Data.self),
               let ui = UIImage(data: data),
               let jpeg = ui.jpegData(compressionQuality: 0.85) {
                out.append(.init(id: UUID(), data: jpeg, preview: ui))
            }
        }
        pickedImages = out
    }

    func removeImage(_ img: PickedImage) {
        pickedImages.removeAll { $0.id == img.id }
    }

    /// Upload images (if any) → create the job. Returns the created Job.
    func submit() async throws -> Job {
        submitting = true; error = nil
        defer { submitting = false }

        guard let coord = pickedCoordinate,
              let price = Decimal(string: priceText) else {
            throw APIError.upload("Fill all required fields.")
        }

        var keys: [String] = []
        if !pickedImages.isEmpty {
            let payload = pickedImages.enumerated().map { idx, img in
                (filename: "photo\(idx).jpg", data: img.data, mime: "image/jpeg")
            }
            let uploaded = try await APIClient.shared.uploadImages(payload)
            keys = uploaded.map(\.key)
        }

        let req = CreateJobRequest(
            title: title.trimmingCharacters(in: .whitespaces),
            description: description.trimmingCharacters(in: .whitespacesAndNewlines),
            category: category.trimmingCharacters(in: .whitespaces),
            priceAmount: price,
            priceCurrency: currency,
            latitude: coord.latitude,
            longitude: coord.longitude,
            radiusMeters: Int(radiusMeters),
            imageKeys: keys)

        return try await APIClient.shared.createJob(req)
    }
}

struct PickedImage: Identifiable, Hashable {
    let id: UUID
    let data: Data
    let preview: UIImage

    static func == (lhs: PickedImage, rhs: PickedImage) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

// ============================================================================

struct CreateJobView: View {
    @State private var model = CreateJobModel()
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var createdJob: Job?

    @Environment(LocationService.self) private var location
    @Environment(SessionStore.self) private var session

    var body: some View {
        NavigationStack {
            GlassScreen {
                ScrollView {
                    VStack(spacing: 18) {
                        if !session.isAuthenticated {
                            signInPrompt
                        } else {
                            basicsSection
                            photosSection
                            locationSection
                            submitSection
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Post a Job")
            .navigationBarTitleDisplayMode(.large)
            .toolbarBackground(.ultraThinMaterial, for: .navigationBar)
            .navigationDestination(item: $createdJob) { JobDetailView(job: $0) }
        }
        .onChange(of: pickerItems) { _, new in
            Task { await model.ingest(items: new) }
        }
        .onAppear {
            // Prime the map at the user's location on first open.
            if model.pickedCoordinate == nil, let c = location.lastLocation {
                model.pickedCoordinate = c
            }
        }
    }

    // MARK: Sections

    private var signInPrompt: some View {
        GlassCard {
            VStack(spacing: 12) {
                Image(systemName: "person.crop.circle.badge.exclamationmark")
                    .font(.system(size: 44))
                    .foregroundStyle(.secondary)
                Text("Sign in to post a job")
                    .font(.headline)
                Text("You'll need an account so responders can reach you.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(24)
        }
    }

    private var basicsSection: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                field("Title", systemImage: "textformat") {
                    TextField("e.g. Assemble IKEA desk", text: $model.title)
                }
                Divider().opacity(0.3)
                field("Description", systemImage: "text.alignleft") {
                    TextField("Add some details…", text: $model.description, axis: .vertical)
                        .lineLimit(3...6)
                }
                Divider().opacity(0.3)
                field("Category", systemImage: "tag") {
                    TextField("e.g. furniture, plumbing", text: $model.category)
                        .textInputAutocapitalization(.never)
                }
                Divider().opacity(0.3)
                field("Budget", systemImage: "dollarsign") {
                    HStack {
                        Text(model.currency).foregroundStyle(.secondary)
                        TextField("0.00", text: $model.priceText)
                            .keyboardType(.decimalPad)
                    }
                }
            }
            .padding(16)
        }
    }

    private var photosSection: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Photos", systemImage: "photo.on.rectangle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(model.pickedImages.count)/5")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(model.pickedImages) { img in
                            thumb(img)
                        }
                        if model.pickedImages.count < 5 {
                            PhotosPicker(
                                selection: $pickerItems,
                                maxSelectionCount: 5,
                                matching: .images,
                                photoLibrary: .shared()
                            ) {
                                addTile
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
    }

    private var locationSection: some View {
        GlassCard(cornerRadius: 24) {
            VStack(alignment: .leading, spacing: 12) {
                Label("Location & radius", systemImage: "mappin.and.ellipse")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.top, 16)

                LocationPicker(
                    coordinate: $model.pickedCoordinate,
                    radiusMeters: model.radiusMeters)
                    .frame(height: 220)

                VStack(spacing: 6) {
                    HStack {
                        Text("Radius")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(formattedRadius)
                            .font(.caption).bold()
                            .monospacedDigit()
                    }
                    Slider(value: $model.radiusMeters, in: 500...30_000, step: 500)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
        }
    }

    private var submitSection: some View {
        VStack(spacing: 10) {
            if let err = model.error {
                Label(err, systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button(action: submit) {
                if model.submitting {
                    ProgressView().tint(.primary)
                } else {
                    Label("Post Job", systemImage: "arrow.up.circle.fill")
                }
            }
            .buttonStyle(GlassButtonStyle())
            .disabled(!model.canSubmit)
        }
    }

    // MARK: Subviews

    private func field<Content: View>(
        _ title: String,
        systemImage: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: systemImage)
                .font(.caption)
                .foregroundStyle(.secondary)
            content()
                .textFieldStyle(.plain)
        }
    }

    private func thumb(_ img: PickedImage) -> some View {
        Image(uiImage: img.preview)
            .resizable()
            .scaledToFill()
            .frame(width: 82, height: 82)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(alignment: .topTrailing) {
                Button {
                    model.removeImage(img)
                    pickerItems.removeAll()  // force a clean re-pick next time
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.white, .black.opacity(0.5))
                }
                .padding(4)
            }
    }

    private var addTile: some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(.thinMaterial)
            .frame(width: 82, height: 82)
            .overlay {
                VStack(spacing: 4) {
                    Image(systemName: "plus")
                        .font(.title3)
                    Text("Add").font(.caption2)
                }
                .foregroundStyle(.secondary)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(.white.opacity(0.3), lineWidth: 1)
            }
    }

    private var formattedRadius: String {
        let m = Int(model.radiusMeters)
        return m < 1000 ? "\(m) m" : String(format: "%.1f km", Double(m) / 1000)
    }

    // MARK: Actions

    private func submit() {
        Task {
            do {
                let job = try await model.submit()
                // Reset form for next time, then navigate.
                model.title = ""; model.description = ""; model.category = ""
                model.priceText = ""; model.pickedImages = []; pickerItems = []
                createdJob = job
            } catch {
                model.error = error.localizedDescription
            }
        }
    }
}

// ============================================================================
// Map with a fixed center crosshair. Pan the map; the pin stays centered.
// On idle, we read the visible region's center as the picked coordinate.
// ============================================================================

private struct LocationPicker: View {
    @Binding var coordinate: CLLocationCoordinate2D?
    let radiusMeters: Double

    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        ZStack {
            Map(position: $camera) {
                if let c = coordinate {
                    MapCircle(center: c, radius: radiusMeters)
                        .foregroundStyle(.teal.opacity(0.15))
                        .stroke(.teal.opacity(0.6), lineWidth: 2)
                }
            }
            .mapStyle(.standard)
            .onMapCameraChange(frequency: .onEnd) { ctx in
                coordinate = ctx.region.center
            }

            // Center crosshair — this is the "pin" the user positions by panning.
            Image(systemName: "mappin")
                .font(.title)
                .foregroundStyle(.indigo)
                .shadow(radius: 2)
                .offset(y: -12) // tip-of-pin sits on center
        }
        .onAppear {
            if let c = coordinate {
                camera = .region(.init(center: c, latitudinalMeters: 6000, longitudinalMeters: 6000))
            }
        }
    }
}
