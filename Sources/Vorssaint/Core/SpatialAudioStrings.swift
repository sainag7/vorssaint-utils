// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

/// The mixer's spatial audio: the per-app switch and the two switches that
/// apply to every spatialized app.
struct SpatialAudioStrings {
    let title: String
    let turnOn: String
    let turnOff: String
    let caption: String
    let headTracking: String
    let headTrackingCaption: String
    let roomAmbience: String
    let roomAmbienceCaption: String
    let airPlayNote: String

    static func localized(_ language: AppLanguage) -> SpatialAudioStrings {
        switch language {
        case .enUS: return .init(
            title: "Spatial Audio",
            turnOn: "Turn On Spatial Audio",
            turnOff: "Turn Off Spatial Audio",
            caption: "Plays an app through Apple’s spatial audio. Turn it on for each app from its row.",
            headTracking: "Head Tracking",
            headTrackingCaption: "Keeps the sound in place as you turn your head, with AirPods that support it.",
            roomAmbience: "Room Ambience",
            roomAmbienceCaption: "Adds Apple’s room sound, closer to Spatialize Stereo.",
            airPlayNote: "Spatial Audio doesn’t apply on AirPlay speakers.")
        case .ptBR: return .init(
            title: "Áudio Espacial",
            turnOn: "Ativar Áudio Espacial",
            turnOff: "Desativar Áudio Espacial",
            caption: "Reproduz um app pelo áudio espacial da Apple. Ative para cada app na linha dele.",
            headTracking: "Rastreamento de Cabeça",
            headTrackingCaption: "Mantém o som no lugar ao virar a cabeça, com AirPods compatíveis.",
            roomAmbience: "Ambiente de Sala",
            roomAmbienceCaption: "Adiciona o som de sala da Apple, mais próximo de Espacializar Estéreo.",
            airPlayNote: "O Áudio Espacial não se aplica a alto-falantes AirPlay.")
        case .tr: return .init(
            title: "Uzamsal Ses",
            turnOn: "Uzamsal Sesi Aç",
            turnOff: "Uzamsal Sesi Kapat",
            caption: "Bir uygulamayı Apple’ın uzamsal sesiyle çalar. Her uygulama için kendi satırından açın.",
            headTracking: "Baş Takibi",
            headTrackingCaption: "Destekleyen AirPods ile başınızı çevirdiğinizde sesi yerinde tutar.",
            roomAmbience: "Oda Ambiyansı",
            roomAmbienceCaption: "Apple’ın oda sesini ekler, Stereoyu Uzamsallaştır’a daha yakındır.",
            airPlayNote: "Uzamsal Ses AirPlay hoparlörlerinde uygulanmaz.")
        case .ru: return .init(
            title: "Пространственное аудио",
            turnOn: "Включить пространственное аудио",
            turnOff: "Выключить пространственное аудио",
            caption: "Воспроизводит приложение через пространственное аудио Apple. Включается для каждого приложения в его строке.",
            headTracking: "Отслеживание движений головы",
            headTrackingCaption: "Звук остается на месте, когда вы поворачиваете голову, с поддерживающими это AirPods.",
            roomAmbience: "Звучание комнаты",
            roomAmbienceCaption: "Добавляет звучание комнаты Apple, ближе к функции «Пространственное стерео».",
            airPlayNote: "Пространственное аудио не применяется к колонкам AirPlay.")
        case .es: return .init(
            title: "Audio espacial",
            turnOn: "Activar el audio espacial",
            turnOff: "Desactivar el audio espacial",
            caption: "Reproduce una app con el audio espacial de Apple. Actívalo para cada app desde su fila.",
            headTracking: "Seguimiento de la cabeza",
            headTrackingCaption: "Mantiene el sonido en su sitio al girar la cabeza, con AirPods compatibles.",
            roomAmbience: "Ambiente de sala",
            roomAmbienceCaption: "Añade el sonido de sala de Apple, más parecido a Espacializar estéreo.",
            airPlayNote: "El audio espacial no se aplica a los altavoces AirPlay.")
        case .sk: return .init(
            title: "Priestorový zvuk",
            turnOn: "Zapnúť priestorový zvuk",
            turnOff: "Vypnúť priestorový zvuk",
            caption: "Prehráva aplikáciu cez priestorový zvuk od Apple. Zapína sa pre každú aplikáciu v jej riadku.",
            headTracking: "Sledovanie hlavy",
            headTrackingCaption: "Pri otáčaní hlavy drží zvuk na mieste, s podporovanými AirPods.",
            roomAmbience: "Zvuk miestnosti",
            roomAmbienceCaption: "Pridá zvuk miestnosti od Apple, bližšie k funkcii Priestorové stereo.",
            airPlayNote: "Priestorový zvuk sa na reproduktoroch AirPlay nepoužije.")
        case .de: return .init(
            title: "3D-Audio",
            turnOn: "3D-Audio einschalten",
            turnOff: "3D-Audio ausschalten",
            caption: "Spielt eine App über Apples 3D-Audio ab. Für jede App in ihrer Zeile einschalten.",
            headTracking: "Kopfbewegungen folgen",
            headTrackingCaption: "Hält den Klang an seinem Platz, wenn du den Kopf drehst, mit unterstützten AirPods.",
            roomAmbience: "Raumklang",
            roomAmbienceCaption: "Fügt Apples Raumklang hinzu, näher an „Stereo räumlich darstellen“.",
            airPlayNote: "3D-Audio gilt nicht für AirPlay-Lautsprecher.")
        case .fr: return .init(
            title: "Audio spatial",
            turnOn: "Activer l’audio spatial",
            turnOff: "Désactiver l’audio spatial",
            caption: "Lit une app avec l’audio spatial d’Apple. Activez-le pour chaque app depuis sa ligne.",
            headTracking: "Suivi des mouvements de la tête",
            headTrackingCaption: "Garde le son en place quand vous tournez la tête, avec des AirPods compatibles.",
            roomAmbience: "Ambiance de pièce",
            roomAmbienceCaption: "Ajoute le son de pièce d’Apple, plus proche de Spatialiser la stéréo.",
            airPlayNote: "L’audio spatial ne s’applique pas aux haut-parleurs AirPlay.")
        case .it: return .init(
            title: "Audio spaziale",
            turnOn: "Attiva l’audio spaziale",
            turnOff: "Disattiva l’audio spaziale",
            caption: "Riproduce un’app con l’audio spaziale di Apple. Attivalo per ogni app dalla sua riga.",
            headTracking: "Rilevamento dei movimenti della testa",
            headTrackingCaption: "Mantiene il suono al suo posto quando giri la testa, con AirPods compatibili.",
            roomAmbience: "Ambiente della stanza",
            roomAmbienceCaption: "Aggiunge il suono della stanza di Apple, più vicino a Spazializza stereo.",
            airPlayNote: "L’audio spaziale non si applica agli altoparlanti AirPlay.")
        case .ja: return .init(
            title: "空間オーディオ",
            turnOn: "空間オーディオをオンにする",
            turnOff: "空間オーディオをオフにする",
            caption: "アプリをAppleの空間オーディオで再生します。アプリごとに行からオンにします。",
            headTracking: "ヘッドトラッキング",
            headTrackingCaption: "対応するAirPodsで、頭の向きを変えても音の位置を保ちます。",
            roomAmbience: "ルームアンビエンス",
            roomAmbienceCaption: "Appleの部屋の響きを加え、「ステレオを空間化」に近づけます。",
            airPlayNote: "空間オーディオはAirPlayスピーカーには適用されません。")
        case .ko: return .init(
            title: "공간 음향",
            turnOn: "공간 음향 켜기",
            turnOff: "공간 음향 끄기",
            caption: "앱을 Apple의 공간 음향으로 재생합니다. 앱마다 해당 행에서 켜세요.",
            headTracking: "머리 추적",
            headTrackingCaption: "지원되는 AirPods에서 머리를 돌려도 소리를 제자리에 유지합니다.",
            roomAmbience: "방 울림",
            roomAmbienceCaption: "Apple의 방 울림을 더해 스테레오 공간화에 더 가깝게 들립니다.",
            airPlayNote: "공간 음향은 AirPlay 스피커에는 적용되지 않습니다.")
        case .uk: return .init(
            title: "Просторове аудіо",
            turnOn: "Увімкнути просторове аудіо",
            turnOff: "Вимкнути просторове аудіо",
            caption: "Відтворює програму через просторове аудіо Apple. Вмикається для кожної програми в її рядку.",
            headTracking: "Відстеження голови",
            headTrackingCaption: "Утримує звук на місці, коли ви повертаєте голову, з сумісними AirPods.",
            roomAmbience: "Звучання кімнати",
            roomAmbienceCaption: "Додає звучання кімнати Apple, ближче до «Просторового стерео».",
            airPlayNote: "Просторове аудіо не застосовується до динаміків AirPlay.")
        case .zhHans: return .init(
            title: "空间音频",
            turnOn: "打开空间音频",
            turnOff: "关闭空间音频",
            caption: "通过 Apple 空间音频播放应用。在每个应用的行中分别打开。",
            headTracking: "头部追踪",
            headTrackingCaption: "使用支持的 AirPods 时，转头后声音仍保持在原位。",
            roomAmbience: "房间氛围",
            roomAmbienceCaption: "加入 Apple 的房间声效，更接近“空间化立体声”。",
            airPlayNote: "空间音频不适用于隔空播放扬声器。")
        case .zhTW: return .init(
            title: "空間音訊",
            turnOn: "開啟空間音訊",
            turnOff: "關閉空間音訊",
            caption: "透過 Apple 空間音訊播放 App。在每個 App 的列中個別開啟。",
            headTracking: "頭部追蹤",
            headTrackingCaption: "使用支援的 AirPods 時，轉頭後聲音仍維持在原位。",
            roomAmbience: "房間氛圍",
            roomAmbienceCaption: "加入 Apple 的房間聲效，更接近「空間化立體聲」。",
            airPlayNote: "空間音訊不適用於 AirPlay 揚聲器。")
        case .zhHK: return .init(
            title: "空間音訊",
            turnOn: "開啟空間音訊",
            turnOff: "關閉空間音訊",
            caption: "透過 Apple 空間音訊播放 App。在每個 App 的列中個別開啟。",
            headTracking: "頭部追蹤",
            headTrackingCaption: "使用支援的 AirPods 時，轉頭後聲音仍保持在原位。",
            roomAmbience: "房間氛圍",
            roomAmbienceCaption: "加入 Apple 的房間聲效，更接近「空間化立體聲」。",
            airPlayNote: "空間音訊不適用於 AirPlay 揚聲器。")
        }
    }
}
