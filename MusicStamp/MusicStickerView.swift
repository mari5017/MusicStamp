//
//  MusicStickerView.swift
//  MusicStamp
//
//  Created by 藤平真里奈 on 2026/03/28.
//

import UIKit

final class MusicStickerView: UIView {

    private enum Constants {
        static let rotationAnimationKey = "recordRotationAnimation"
    }

    @IBInspectable var recordVerticalOffset: CGFloat = 4 {
        didSet {
            recordTopConstraint?.constant = recordVerticalOffset
            setNeedsLayout()
        }
    }

    @IBInspectable var recordHorizontalOffset: CGFloat = 0 {
        didSet {
            recordCenterXConstraint?.constant = recordHorizontalOffset
            setNeedsLayout()
        }
    }

    @IBInspectable var textVerticalOffset: CGFloat = 10 {
        didSet {
            titleTopConstraint?.constant = textVerticalOffset
            setNeedsLayout()
        }
    }

    @IBInspectable var textHorizontalOffset: CGFloat = 0 {
        didSet {
            titleCenterXConstraint?.constant = textHorizontalOffset
            setNeedsLayout()
        }
    }

    private let imageLoader = ArtworkImageLoader.shared

    private let recordShadowView = UIView()
    private let recordView = UIView()
    private let recordContentView = UIView()
    private let centerLabelView = UIView()
    private let artworkImageView = UIImageView()
    private let labelOverlayView = UIView()
    private let playBadgeView = UIView()
    private let playImageView = UIImageView()
    private let selectionBadgeView = UIView()
    private let selectionImageView = UIImageView()
    private let titleLabel = UILabel()
    private let artistLabel = UILabel()
    private let grooveLayer = CAShapeLayer()
    private let outerRingLayer = CAShapeLayer()
    private let topHighlightLayer = CAShapeLayer()
    private let sideHighlightLayer = CAShapeLayer()
    private let recordMaskLayer = CAShapeLayer()
    private let centerLabelMaskLayer = CAShapeLayer()

    private var imageLoadTask: Task<Void, Never>?
    private var recordTopConstraint: NSLayoutConstraint?
    private var recordCenterXConstraint: NSLayoutConstraint?
    private var titleTopConstraint: NSLayoutConstraint?
    private var titleCenterXConstraint: NSLayoutConstraint?

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureLayout()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configureLayout()
    }

    deinit {
        imageLoadTask?.cancel()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateTypography()
        updateRecordAppearance()
    }

    func configure(with song: StickerSong, isPlaying: Bool, isSelected: Bool = false) {
        titleLabel.text = song.title
        artistLabel.text = song.artistName.uppercased()
        setPlaying(isPlaying)
        setSelected(isSelected)
        artworkImageView.image = nil

        imageLoadTask?.cancel()
        imageLoadTask = Task { [weak self] in
            guard let self else { return }

            let image = await imageLoader.loadImage(from: song.artworkURL)
            guard !Task.isCancelled else { return }

            await MainActor.run {
                self.artworkImageView.image = image ?? UIImage(systemName: "music.note")
                self.artworkImageView.tintColor = UIColor(white: 0.48, alpha: 0.95)
                self.artworkImageView.contentMode = image == nil ? .scaleAspectFit : .scaleAspectFill
                self.artworkImageView.backgroundColor = UIColor(white: 0.95, alpha: 1.0)
                self.artworkImageView.alpha = image == nil ? 0.84 : 1.0
            }
        }
    }

    func setPlaying(_ playing: Bool) {
        playImageView.image = UIImage(systemName: playing ? "pause.fill" : "play.fill")

        if playing {
            startRotatingRecord()
        } else {
            stopRotatingRecord()
        }
    }

    func setSelected(_ selected: Bool) {
        selectionBadgeView.isHidden = !selected
        recordView.layer.borderColor = selected
            ? UIColor.systemPink.cgColor
            : UIColor(red: 0.15, green: 0.15, blue: 0.17, alpha: 1.0).cgColor
        recordView.layer.borderWidth = selected ? 5 : 3
    }

    private func configureLayout() {
        translatesAutoresizingMaskIntoConstraints = false
        backgroundColor = .clear
        isOpaque = false
        clipsToBounds = false
        layer.masksToBounds = false

        [
            recordShadowView,
            recordView,
            recordContentView,
            centerLabelView,
            artworkImageView,
            labelOverlayView,
            playBadgeView,
            playImageView,
            selectionBadgeView,
            selectionImageView,
            titleLabel,
            artistLabel
        ].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
        }

        recordShadowView.backgroundColor = .clear
        recordShadowView.isOpaque = false
        recordShadowView.layer.shadowColor = UIColor.black.cgColor
        recordShadowView.layer.shadowOpacity = 0.25
        recordShadowView.layer.shadowOffset = CGSize(width: 0, height: 9)
        recordShadowView.layer.shadowRadius = 16


        recordView.backgroundColor = UIColor(red: 0.09, green: 0.09, blue: 0.10, alpha: 1.0)
        recordView.isOpaque = false
        recordView.layer.borderWidth = 3
        recordView.layer.borderColor = UIColor(red: 0.15, green: 0.15, blue: 0.17, alpha: 1.0).cgColor
        recordView.layer.masksToBounds = true

        recordContentView.backgroundColor = UIColor(red: 0.09, green: 0.09, blue: 0.10, alpha: 1.0)
        recordContentView.isOpaque = false
        recordContentView.layer.addSublayer(grooveLayer)
        recordContentView.layer.addSublayer(outerRingLayer)

        grooveLayer.fillColor = UIColor.clear.cgColor
        grooveLayer.strokeColor = UIColor(white: 1.0, alpha: 0.10).cgColor
        grooveLayer.lineWidth = 1.15

        outerRingLayer.fillColor = UIColor.clear.cgColor
        outerRingLayer.strokeColor = UIColor(white: 1.0, alpha: 0.16).cgColor
        outerRingLayer.lineWidth = 2.0

        topHighlightLayer.fillColor = UIColor.clear.cgColor
        topHighlightLayer.strokeColor = UIColor(white: 1.0, alpha: 0.18).cgColor
        topHighlightLayer.lineWidth = 12
        topHighlightLayer.lineCap = .round

        sideHighlightLayer.fillColor = UIColor.clear.cgColor
        sideHighlightLayer.strokeColor = UIColor(white: 1.0, alpha: 0.10).cgColor
        sideHighlightLayer.lineWidth = 9
        sideHighlightLayer.lineCap = .round

        centerLabelView.backgroundColor = UIColor(red: 0.84, green: 0.84, blue: 0.84, alpha: 1.0)
        centerLabelView.isOpaque = false
        centerLabelView.layer.borderWidth = 2
        centerLabelView.layer.borderColor = UIColor(white: 1.0, alpha: 0.35).cgColor
        centerLabelView.clipsToBounds = true

        artworkImageView.backgroundColor = UIColor(white: 0.95, alpha: 1.0)
        artworkImageView.clipsToBounds = true
        artworkImageView.contentMode = .scaleAspectFill

        labelOverlayView.backgroundColor = UIColor(white: 0.95, alpha: 0.14)

        playBadgeView.backgroundColor = UIColor(white: 1.0, alpha: 0.95)
        playBadgeView.layer.shadowColor = UIColor.black.cgColor
        playBadgeView.layer.shadowOpacity = 0.12
        playBadgeView.layer.shadowOffset = CGSize(width: 0, height: 4)
        playBadgeView.layer.shadowRadius = 6

        playImageView.image = UIImage(systemName: "play.fill")
        playImageView.tintColor = UIColor(red: 0.50, green: 0.50, blue: 0.52, alpha: 1.0)
        playImageView.contentMode = .scaleAspectFit

        selectionBadgeView.backgroundColor = .systemPink
        selectionBadgeView.layer.borderWidth = 2
        selectionBadgeView.layer.borderColor = UIColor.white.cgColor
        selectionBadgeView.layer.shadowColor = UIColor.black.cgColor
        selectionBadgeView.layer.shadowOpacity = 0.18
        selectionBadgeView.layer.shadowOffset = CGSize(width: 0, height: 2)
        selectionBadgeView.layer.shadowRadius = 4
        selectionBadgeView.isHidden = true

        selectionImageView.image = UIImage(systemName: "checkmark")
        selectionImageView.tintColor = .white
        selectionImageView.contentMode = .scaleAspectFit

        titleLabel.textAlignment = .center
        titleLabel.backgroundColor = .clear
        titleLabel.isOpaque = false
        titleLabel.textColor = .black
        titleLabel.numberOfLines = 2
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.65
        titleLabel.lineBreakMode = .byTruncatingTail

        artistLabel.textAlignment = .center
        artistLabel.backgroundColor = .clear
        artistLabel.isOpaque = false
        artistLabel.textColor = UIColor(red: 0.35, green: 0.35, blue: 0.37, alpha: 1.0)
        artistLabel.numberOfLines = 2
        artistLabel.adjustsFontSizeToFitWidth = true
        artistLabel.minimumScaleFactor = 0.70
        artistLabel.lineBreakMode = .byTruncatingTail

        addSubview(recordShadowView)
        addSubview(titleLabel)
        addSubview(artistLabel)

        recordShadowView.addSubview(recordView)
        recordView.addSubview(recordContentView)
        recordContentView.addSubview(centerLabelView)
        centerLabelView.addSubview(artworkImageView)
        centerLabelView.addSubview(labelOverlayView)
        recordShadowView.addSubview(playBadgeView)
        playBadgeView.addSubview(playImageView)
        recordShadowView.addSubview(selectionBadgeView)
        selectionBadgeView.addSubview(selectionImageView)
        recordContentView.layer.addSublayer(topHighlightLayer)
        recordContentView.layer.addSublayer(sideHighlightLayer)

        let recordTopConstraint = recordShadowView.topAnchor.constraint(
            equalTo: topAnchor,
            constant: recordVerticalOffset
        )
        let recordCenterXConstraint = recordShadowView.centerXAnchor.constraint(
            equalTo: centerXAnchor,
            constant: recordHorizontalOffset
        )
        self.recordTopConstraint = recordTopConstraint
        self.recordCenterXConstraint = recordCenterXConstraint

        let titleTopConstraint = titleLabel.topAnchor.constraint(
            equalTo: recordShadowView.bottomAnchor,
            constant: textVerticalOffset
        )
        let titleCenterXConstraint = titleLabel.centerXAnchor.constraint(
            equalTo: recordShadowView.centerXAnchor,
            constant: textHorizontalOffset
        )
        self.titleTopConstraint = titleTopConstraint
        self.titleCenterXConstraint = titleCenterXConstraint

        NSLayoutConstraint.activate([
            recordTopConstraint,
            recordCenterXConstraint,
            recordShadowView.widthAnchor.constraint(equalTo: widthAnchor),
            recordShadowView.heightAnchor.constraint(equalTo: recordShadowView.widthAnchor),

            recordView.topAnchor.constraint(equalTo: recordShadowView.topAnchor),
            recordView.leadingAnchor.constraint(equalTo: recordShadowView.leadingAnchor),
            recordView.trailingAnchor.constraint(equalTo: recordShadowView.trailingAnchor),
            recordView.bottomAnchor.constraint(equalTo: recordShadowView.bottomAnchor),

            recordContentView.topAnchor.constraint(equalTo: recordView.topAnchor),
            recordContentView.leadingAnchor.constraint(equalTo: recordView.leadingAnchor),
            recordContentView.trailingAnchor.constraint(equalTo: recordView.trailingAnchor),
            recordContentView.bottomAnchor.constraint(equalTo: recordView.bottomAnchor),

            centerLabelView.centerXAnchor.constraint(equalTo: recordContentView.centerXAnchor),
            centerLabelView.centerYAnchor.constraint(equalTo: recordContentView.centerYAnchor),
            centerLabelView.widthAnchor.constraint(equalTo: recordContentView.widthAnchor, multiplier: 0.60),
            centerLabelView.heightAnchor.constraint(equalTo: centerLabelView.widthAnchor),

            artworkImageView.topAnchor.constraint(equalTo: centerLabelView.topAnchor, constant: 4),
            artworkImageView.leadingAnchor.constraint(equalTo: centerLabelView.leadingAnchor, constant: 4),
            artworkImageView.trailingAnchor.constraint(equalTo: centerLabelView.trailingAnchor, constant: -4),
            artworkImageView.bottomAnchor.constraint(equalTo: centerLabelView.bottomAnchor, constant: -4),

            labelOverlayView.topAnchor.constraint(equalTo: centerLabelView.topAnchor),
            labelOverlayView.leadingAnchor.constraint(equalTo: centerLabelView.leadingAnchor),
            labelOverlayView.trailingAnchor.constraint(equalTo: centerLabelView.trailingAnchor),
            labelOverlayView.bottomAnchor.constraint(equalTo: centerLabelView.bottomAnchor),

            playBadgeView.centerXAnchor.constraint(equalTo: recordShadowView.centerXAnchor),
            playBadgeView.centerYAnchor.constraint(equalTo: recordShadowView.centerYAnchor),
            playBadgeView.widthAnchor.constraint(equalTo: centerLabelView.widthAnchor, multiplier: 0.60),
            playBadgeView.heightAnchor.constraint(equalTo: playBadgeView.widthAnchor),

            playImageView.centerXAnchor.constraint(equalTo: playBadgeView.centerXAnchor, constant: 2),
            playImageView.centerYAnchor.constraint(equalTo: playBadgeView.centerYAnchor),
            playImageView.widthAnchor.constraint(equalTo: playBadgeView.widthAnchor, multiplier: 0.56),
            playImageView.heightAnchor.constraint(equalTo: playImageView.widthAnchor),

            selectionBadgeView.topAnchor.constraint(equalTo: recordShadowView.topAnchor, constant: 8),
            selectionBadgeView.trailingAnchor.constraint(equalTo: recordShadowView.trailingAnchor, constant: -8),
            selectionBadgeView.widthAnchor.constraint(equalToConstant: 28),
            selectionBadgeView.heightAnchor.constraint(equalTo: selectionBadgeView.widthAnchor),

            selectionImageView.centerXAnchor.constraint(equalTo: selectionBadgeView.centerXAnchor),
            selectionImageView.centerYAnchor.constraint(equalTo: selectionBadgeView.centerYAnchor),
            selectionImageView.widthAnchor.constraint(equalTo: selectionBadgeView.widthAnchor, multiplier: 0.52),
            selectionImageView.heightAnchor.constraint(equalTo: selectionImageView.widthAnchor),

            titleTopConstraint,
            titleCenterXConstraint,
            titleLabel.widthAnchor.constraint(equalTo: widthAnchor),

            artistLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 3),
            artistLabel.centerXAnchor.constraint(equalTo: titleLabel.centerXAnchor),
            artistLabel.widthAnchor.constraint(equalTo: titleLabel.widthAnchor),
            artistLabel.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor)
        ])
    }

    private func updateTypography() {
        let titleSize = min(max(bounds.width * 0.18, 15), 24)
        let artistSize = min(max(bounds.width * 0.11, 10), 17)

        titleLabel.font = .systemFont(ofSize: titleSize, weight: .black)
        artistLabel.font = .systemFont(ofSize: artistSize, weight: .semibold)
    }

    private func updateRecordAppearance() {
        guard recordView.bounds.width > 0, recordView.bounds.height > 0 else { return }

        let recordPath = UIBezierPath(ovalIn: recordView.bounds)
        recordMaskLayer.frame = recordView.bounds
        recordMaskLayer.path = recordPath.cgPath
        recordView.layer.mask = recordMaskLayer
        recordView.layer.cornerRadius = recordView.bounds.width / 2

        let shadowPath = UIBezierPath(ovalIn: recordShadowView.bounds)
        recordShadowView.layer.shadowPath = shadowPath.cgPath

        grooveLayer.frame = recordContentView.bounds
        grooveLayer.path = makeGroovePath(in: recordContentView.bounds).cgPath

        outerRingLayer.frame = recordContentView.bounds
        outerRingLayer.path = makeOuterRingPath(in: recordContentView.bounds).cgPath
        topHighlightLayer.frame = recordContentView.bounds
        topHighlightLayer.path = makeTopHighlightPath(in: recordContentView.bounds).cgPath
        sideHighlightLayer.frame = recordContentView.bounds
        sideHighlightLayer.path = makeSideHighlightPath(in: recordContentView.bounds).cgPath

        let centerLabelPath = UIBezierPath(ovalIn: centerLabelView.bounds)
        centerLabelMaskLayer.frame = centerLabelView.bounds
        centerLabelMaskLayer.path = centerLabelPath.cgPath
        centerLabelView.layer.mask = centerLabelMaskLayer

        playBadgeView.layer.cornerRadius = playBadgeView.bounds.width / 2
        selectionBadgeView.layer.cornerRadius = selectionBadgeView.bounds.width / 2
        artworkImageView.layer.cornerRadius = artworkImageView.bounds.width / 2
    }

    private func makeGroovePath(in rect: CGRect) -> UIBezierPath {
        let path = UIBezierPath()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let maxRadius = min(rect.width, rect.height) / 2
        let grooveScales: [CGFloat] = [0.34, 0.43, 0.52, 0.61, 0.70, 0.79]

        for scale in grooveScales {
            path.append(UIBezierPath(
                arcCenter: center,
                radius: maxRadius * scale,
                startAngle: 0,
                endAngle: CGFloat.pi * 2,
                clockwise: true
            ))
        }

        return path
    }

    private func makeOuterRingPath(in rect: CGRect) -> UIBezierPath {
        let path = UIBezierPath()
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) * 0.33

        path.append(UIBezierPath(
            arcCenter: center,
            radius: radius,
            startAngle: 0,
            endAngle: CGFloat.pi * 2,
            clockwise: true
        ))

        return path
    }

    private func makeTopHighlightPath(in rect: CGRect) -> UIBezierPath {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) * 0.41
        return UIBezierPath(
            arcCenter: center,
            radius: radius,
            startAngle: -.pi * 0.84,
            endAngle: -.pi * 0.16,
            clockwise: true
        )
    }

    private func makeSideHighlightPath(in rect: CGRect) -> UIBezierPath {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) * 0.445
        return UIBezierPath(
            arcCenter: center,
            radius: radius,
            startAngle: -.pi * 0.97,
            endAngle: -.pi * 0.84,
            clockwise: true
        )
    }

    private func startRotatingRecord() {
        guard recordContentView.layer.animation(forKey: Constants.rotationAnimationKey) == nil else { return }

        let animation = CABasicAnimation(keyPath: "transform.rotation.z")
        animation.fromValue = 0
        animation.toValue = CGFloat.pi * 2
        animation.duration = 1.8
        animation.repeatCount = .infinity
        animation.isRemovedOnCompletion = false
        animation.timingFunction = CAMediaTimingFunction(name: .linear)
        recordContentView.layer.add(animation, forKey: Constants.rotationAnimationKey)
    }

    private func stopRotatingRecord() {
        recordContentView.layer.removeAnimation(forKey: Constants.rotationAnimationKey)
    }
}

actor ArtworkImageLoader {
    static let shared = ArtworkImageLoader()

    private let session = URLSession(configuration: .ephemeral)
    private var cache: [URL: UIImage] = [:]

    func loadImage(from url: URL?) async -> UIImage? {
        guard let url else { return nil }

        if let cachedImage = cache[url] {
            return cachedImage
        }

        do {
            let (data, _) = try await session.data(from: url)
            guard let image = UIImage(data: data) else { return nil }
            cache[url] = image
            return image
        } catch {
            return nil
        }
    }
}
