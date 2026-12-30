import SwiftUI

struct IumrahHomeSectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var symbol: String = "square.grid.2x2"

    var body: some View {
        IumrahFoundationSectionTitle(title: title, subtitle: subtitle)
    }
}

struct IumrahTransferServiceView: View {
    @EnvironmentObject private var settings: AppSettingsStore

    @State private var selectedVehicle: TransferVehicleKind = .malibu
    @State private var showPackageOnlyNotice = false
    @State private var trainPreviewSelected = false

    private let vehicles: [TransferVehicleKind] = [.malibu, .carnival, .yukon]
    private let haramainImages = ["HaramainHero", "HaramainGalleryStation", "HaramainGalleryInterior", "HaramainGalleryTrain"]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 7) {
                    Text(localized("Выберите трансфер", "Choose your transfer", "Transferni tanlang", "Трансферни танланг"))
                        .font(IumrahType.display)

                    Text(localized(
                        "Тот же выбор автомобиля и Haramain, который используется внутри iumrah Configurator.",
                        "The same vehicle and Haramain choices used inside iumrah Configurator.",
                        "iumrah Configurator ichidagi xuddi shu avtomobil va Haramain tanlovi.",
                        "iumrah Configurator ичидаги худди шу автомобиль ва Haramain танлови."
                    ))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }

                vehiclePicker
                selectedVehicleInfo
                haramainCard

                if showPackageOnlyNotice {
                    packageOnlyNotice
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                Button {
                    IumrahHaptics.soft()
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.88)) {
                        showPackageOnlyNotice = true
                    }
                } label: {
                    HStack(spacing: 10) {

                        Text(localized("Заказать автомобиль", "Book vehicle", "Avtomobil buyurtma qilish", "Автомобиль буюртма қилиш"))
                            .font(.headline)


                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(IumrahPrimaryButtonStyle())
            }
            .padding(.horizontal, IumrahDesign.pagePadding)
            .padding(.top, 14)
            .padding(.bottom, 48)
        }
        .background(Color.iumrahPageBackground.ignoresSafeArea())
        .navigationTitle("iumrah Transfer")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
    }

    private var vehiclePicker: some View {
        VStack(spacing: 12) {
            TabView(selection: $selectedVehicle) {
                ForEach(vehicles, id: \.self) { vehicle in
                    standaloneVehicleStage(vehicle)
                        .tag(vehicle)
                        .padding(.horizontal, 4)
                }
            }
            .frame(height: 330)
            .tabViewStyle(.page(indexDisplayMode: .never))
            .onChange(of: selectedVehicle) { _, _ in IumrahHaptics.selection() }

            HStack(spacing: 7) {
                ForEach(vehicles, id: \.self) { vehicle in
                    Capsule(style: .continuous)
                        .fill(vehicle == selectedVehicle ? Color.primary : Color.secondary.opacity(0.22))
                        .frame(width: vehicle == selectedVehicle ? 24 : 7, height: 7)
                        .animation(.snappy(duration: 0.2), value: selectedVehicle)
                }
            }
        }
    }

    private func standaloneVehicleStage(_ vehicle: TransferVehicleKind) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .fill(Color.white)

            VStack(spacing: 0) {
                HStack {
                    Text(vehicleClassTitle(vehicle).uppercased())
                        .font(.caption.weight(.bold))
                        .tracking(1.1)
                        .foregroundStyle(Color.secondary)
                    Spacer()
                    Text("0\(vehicles.firstIndex(of: vehicle).map { $0 + 1 } ?? 1)")
                        .font(.system(size: 42, weight: .black, design: .default))
                        .foregroundStyle(Color.black.opacity(0.06))
                }
                .padding(.horizontal, 22)
                .padding(.top, 18)

                Spacer(minLength: 2)

                Image(vehicle.assetName)
                    .resizable()
                    .scaledToFit()
                    .padding(.horizontal, vehicle == .malibu ? 8 : 0)
                    .scaleEffect(vehicle == .malibu ? 1.20 : 1.18)

                Spacer(minLength: 4)

                HStack {
                    Text(vehicle.modelName)
                        .font(IumrahType.sectionTitle)
                        .foregroundStyle(Color.black)
                    Spacer()
                    Label("\(vehicle.passengerCapacity)", systemImage: "person.2.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.secondary)
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 20)
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: 36, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.055), lineWidth: 0.8)
        }
    }

    private var selectedVehicleInfo: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(vehicleClassTitle(selectedVehicle))
                        .font(.caption.weight(.bold))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    Text(selectedVehicle.modelName)
                        .font(IumrahType.sectionTitle)
                }
                Spacer()
                Label(localized("Доступен", "Available", "Mavjud", "Мавжуд"), systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.green)
            }

            Text(vehicleDescription(selectedVehicle))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                transferMetric(icon: "person.2.fill", text: localized("до \(selectedVehicle.passengerCapacity) гостей", "up to \(selectedVehicle.passengerCapacity) guests", "\(selectedVehicle.passengerCapacity) gacha mehmon", "\(selectedVehicle.passengerCapacity) гача меҳмон"))
                transferMetric(icon: "suitcase.fill", text: localized("багаж \(selectedVehicle.luggageCapacity)", "\(selectedVehicle.luggageCapacity) bags", "\(selectedVehicle.luggageCapacity) bagaj", "\(selectedVehicle.luggageCapacity) багаж"))
            }
        }
        .padding(18)
        .iumrahSurface()
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.7)
        }
    }

    private var haramainCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image("HaramainMark")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 48, height: 48)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Haramain High Speed Railway")
                        .font(.headline)
                    Text(localized("Мекка ↔ Медина", "Makkah ↔ Madinah", "Makka ↔ Madina", "Макка ↔ Мадина"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if trainPreviewSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(haramainImages, id: \.self) { name in
                        Image(name)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 238, height: 145)
                            .clipped()
                            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    }
                }
            }
            .contentMargins(.horizontal, 0, for: .scrollContent)

            Text(localized(
                "Можно заменить междугородний участок Мекка ↔ Медина поездом Haramain. Автомобиль до станции и после прибытия остаётся частью трансфера.",
                "You can replace the Makkah ↔ Madinah intercity leg with Haramain. The vehicle to the station and after arrival remains part of the transfer.",
                "Makka ↔ Madina shaharlararo qismini Haramain poyezdiga almashtirish mumkin. Vokzalgacha va keyingi avtomobil transferda qoladi.",
                "Макка ↔ Мадина шаҳарлараро қисмини Haramain поездига алмаштириш мумкин. Вокзалгача ва кейинги автомобиль трансферда қолади."
            ))
            .font(.subheadline)
            .foregroundStyle(.secondary)

            HStack(spacing: 8) {
                transferMetric(icon: "speedometer", text: "300 km/h")
                transferMetric(icon: "clock.fill", text: "≈ 2h 20m")
                transferMetric(icon: "wifi", text: "Wi‑Fi")
            }

            Button {
                trainPreviewSelected.toggle()
                IumrahHaptics.selection()
            } label: {
                HStack {
                    Image(systemName: trainPreviewSelected ? "checkmark.circle.fill" : "plus.circle.fill")
                    Text(trainPreviewSelected
                         ? localized("Поезд выбран", "Train selected", "Poyezd tanlandi", "Поезд танланди")
                         : localized("Выбрать Haramain", "Choose Haramain", "Haramainni tanlash", "Haramainни танлаш"))
                        .font(.headline)
                    Spacer()
                    Image(systemName: trainPreviewSelected ? "checkmark" : "arrow.right")
                        .font(.caption.weight(.bold))
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 17)
                .frame(height: 58)
                .background(trainPreviewSelected ? Color.green : Color.black, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .iumrahSurface()
        .overlay {
            RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous)
                .strokeBorder(trainPreviewSelected ? Color.green.opacity(0.28) : Color.primary.opacity(0.06), lineWidth: 0.8)
        }
    }

    private var packageOnlyNotice: some View {
        HStack(alignment: .top, spacing: 13) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Color(red: 0.92, green: 0.42, blue: 0.08))
            VStack(alignment: .leading, spacing: 5) {
                Text(localized("Пока только внутри Umrah-пакета", "Currently available only inside an Umrah package", "Hozircha faqat Umrah paketi ichida", "Ҳозирча фақат Umrah пакети ичида"))
                    .font(.headline)
                Text(localized(
                    "Отдельное бронирование трансфера ещё не открыто. Соберите Umrah-пакет — выбранный автомобиль и Haramain будут доступны внутри конфигуратора.",
                    "Standalone transfer booking is not open yet. Build an Umrah package and choose the vehicle or Haramain inside the configurator.",
                    "Alohida transfer bronlash hali ochilmagan. Umrah paketini yarating va avtomobil yoki Haramainni konfigurator ichida tanlang.",
                    "Алоҳида трансфер бронлаш ҳали очилмаган. Umrah пакетини яратинг ва автомобиль ёки Haramainни конфигуратор ичида танланг."
                ))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [Color.orange.opacity(0.18), Color.orange.opacity(0.07)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: IumrahDesign.cardRadius, style: .continuous)
                .strokeBorder(Color.orange.opacity(0.22), lineWidth: 0.8)
        }
    }

    private func transferMetric(icon: String, text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .frame(height: 36)
            .background(Color.iumrahRaisedBackground, in: Capsule())
    }

    private func vehicleClassTitle(_ vehicle: TransferVehicleKind) -> String {
        switch vehicle {
        case .carnival: return localized("СЕМЕЙНЫЙ", "FAMILY", "OILAVIY", "ОИЛАВИЙ")
        case .yukon: return "VIP"
        case .malibu: return localized("КОМПАКТНЫЙ", "COMPACT", "IXCHAM", "ИХЧАМ")
        }
    }

    private func vehicleDescription(_ vehicle: TransferVehicleKind) -> String {
        switch vehicle {
        case .carnival:
            return localized("Комфортный минивэн для семьи и небольшой группы.", "A comfortable minivan for families and small groups.", "Oila va kichik guruh uchun qulay miniven.", "Оила ва кичик гуруҳ учун қулай минивен.")
        case .yukon:
            return localized("Просторный VIP SUV для более приватной поездки.", "A spacious VIP SUV for a more private journey.", "Xususiyroq safar uchun keng VIP SUV.", "Хусусийроқ сафар учун кенг VIP SUV.")
        case .malibu:
            return localized("Городской седан для компактного маршрута.", "A city sedan for a compact itinerary.", "Ixcham yo‘nalish uchun shahar sedani.", "Ихчам йўналиш учун шаҳар седани.")
        }
    }

    private func localized(_ ru: String, _ en: String, _ uz: String, _ cy: String) -> String {
        switch settings.language {
        case .russian: return ru
        case .english, .turkish, .indonesian, .malay, .arabic: return en
        case .uzbek: return uz
        case .uzbekCyrillic: return cy
        }
    }
}

