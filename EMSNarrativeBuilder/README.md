# EMS Narrative Builder

**AI-powered ePCR narrative generation for EMS professionals**

A comprehensive native iOS application with backend API for creating accurate, defensible EMS patient care narratives through voice recording, automatic transcription, and AI-powered narrative generation.

## 🚑 Overview

EMS Narrative Builder transforms EMS documentation by:
- **One-tap voice recording** with professional audio quality
- **Automatic transcription** (on-device or server-based)
- **AI field extraction** from transcripts into structured data
- **Narrative generation** in multiple formats (SOAP, CHART, DCHART, Prose)
- **Quality checks** with real-time warnings
- **Offline-first** design for field reliability
- **Zero hallucination** - strict guardrails prevent AI from inventing clinical facts

## ✨ Key Features

### iOS App
- **Voice Recording**: High-quality audio with AVFoundation
  - Bluetooth microphone support
  - Interruption handling (calls, Siri)
  - Waveform visualization
  - Auto-delete after configurable period

- **Transcription**: Dual-mode support
  - On-device (Apple Speech framework) for privacy
  - Server-based (Whisper) for accuracy
  - Hybrid mode with automatic fallback

- **Structured Data Entry**: Complete EMS fields
  - OPQRST (HPI)
  - SAMPLE history
  - Vital signs (multiple sets)
  - Interventions with responses
  - Transport details
  - Refusal documentation

- **Narrative Generation**: Multiple formats
  - SOAP (Subjective, Objective, Assessment, Plan)
  - CHART (Chief Complaint, History, Assessment, Rx/Treatment)
  - DCHART (Dispatch, Chief, History, Assessment, Rx, Transport)
  - Prose (narrative paragraph)
  - Adjustable length (short/standard/detailed)

- **Quality Checks**: Real-time warnings
  - Missing vital signs
  - Missing intervention responses
  - Incomplete HPI/SAMPLE
  - No transfer of care statement
  - Refusal documentation gaps
  - Placeholder text detection

- **Security & Compliance**:
  - FaceID/TouchID authentication
  - Encrypted local database
  - Keychain credential storage
  - Audit logging
  - Role-based access (Clinician/Supervisor/Admin)
  - Auto-delete with configurable retention

- **Offline-First**: Works without connectivity
  - Local transcription option
  - Sync queue for pending operations
  - Conflict resolution
  - Background sync

### Backend API
- **FastAPI** Python server
- **Whisper** transcription (OpenAI)
- **Claude/GPT** for field extraction and narrative generation
- **PostgreSQL** database
- **Docker** containerization
- **Strict guardrails** prevent clinical fact hallucination

## 📋 Requirements

### iOS App
- iOS 16.0+
- Xcode 15.0+
- Swift 5.9+
- Device with microphone (required)
- Face ID/Touch ID capable device (optional)

### Backend
- Python 3.11+
- PostgreSQL 15+
- Docker & Docker Compose (recommended)
- OpenAI API key (for Whisper + GPT)
- OR Anthropic API key (for Claude - recommended for better guardrails)

## 🚀 Quick Start

### Backend Setup

1. **Clone and navigate**:
```bash
cd EMSNarrativeBuilder/Backend
```

2. **Configure environment**:
```bash
cp .env.example .env
# Edit .env with your API keys
nano .env
```

3. **Start with Docker** (recommended):
```bash
docker-compose up -d
```

The API will be available at `http://localhost:8000`
- API docs: `http://localhost:8000/api/docs`
- PgAdmin: `http://localhost:5050` (admin@emsnarrative.com / admin)

4. **Or run locally**:
```bash
pip install -r requirements.txt
uvicorn app.main:app --reload
```

### iOS App Setup

1. **Open Xcode project**:
```bash
open EMSNarrativeBuilder/iOS/EMSNarrativeBuilder.xcodeproj
```

2. **Configure backend URL**:
- Open `SettingsView.swift`
- Set API Base URL to your backend (default: `http://localhost:8000`)

3. **Update Info.plist** permissions:
```xml
<key>NSMicrophoneUsageDescription</key>
<string>Record voice notes for EMS documentation</string>
<key>NSSpeechRecognitionUsageDescription</key>
<string>Transcribe voice recordings to text</string>
<key>NSFaceIDUsageDescription</key>
<string>Authenticate to access patient care records</string>
```

4. **Build and run**:
- Select target device/simulator
- Product → Run (⌘R)

## 📖 Usage Workflow

### Creating a Narrative

1. **Start New Run**
   - Select complaint type
   - Tap "Start Run"

2. **Voice Recording**
   - Tap record button
   - Dictate patient encounter
   - Tap stop when done

3. **Review Transcript**
   - Edit as needed
   - Ensure accuracy

4. **Structured Fields**
   - Auto-populated from transcript
   - Review and complete missing fields
   - Add vital signs and interventions

5. **Generate Narrative**
   - Choose format (SOAP/CHART/DCHART/Prose)
   - Select length (short/standard/detailed)
   - Review quality warnings
   - Generate narrative

6. **Copy to ePCR**
   - Tap "Copy Full Narrative"
   - Paste into ImageTrend or other ePCR system

## 🔒 Security & Compliance

### Data Protection
- **Local encryption**: iOS Data Protection (NSFileProtectionComplete)
- **Keychain storage**: API tokens and credentials
- **Biometric auth**: Optional FaceID/TouchID
- **Audit logging**: All actions tracked

### PHI Handling
- **Minimal PHI mode**: Disable name/DOB storage
- **Auto-delete**: Configurable retention (default 30 days)
- **Audio deletion**: Auto-delete after 24 hours (configurable)
- **No cloud sync**: All data local unless explicitly synced

### HIPAA Considerations
⚠️ **IMPORTANT**: This application handles protected health information (PHI). When deploying:
- Ensure backend is HIPAA-compliant infrastructure
- Use secure connections (HTTPS/TLS)
- Implement Business Associate Agreements with AI providers
- Review data retention policies with legal counsel
- Conduct security risk assessment

## 🛡️ AI Guardrails

### Critical Rules (NEVER Violated)
1. **No clinical fact hallucination**: AI never invents vitals, medications, procedures, times, or findings
2. **Placeholder insertion**: Missing critical data uses `[NOT PROVIDED]` markers
3. **No diagnosis**: Documentation stays within EMS scope
4. **Exact quotes**: Patient statements preserved verbatim
5. **Explicit extraction**: Only documented information extracted

### Implementation
- **System prompts**: Strict instructions to AI models
- **Temperature settings**: Low (0.1-0.3) for consistency
- **Output validation**: Backend checks for placeholders
- **Quality warnings**: Alert on missing critical data

## 📊 Example Scenarios

See `/Examples/sample_scenarios.json` for:
- Chest Pain (STEMI)
- Hypoglycemia with refusal
- MVC with trauma
- Overdose
- Fall with refusal

Each includes:
- Sample transcript
- Expected field extraction
- Quality check expectations

## 🔌 ImageTrend Integration

Optional modular integration:
- Field mapping to ImageTrend PCR format
- Copy/paste utilities
- JSON/PDF export
- Agency-specific configuration required

See `iOS/EMSNarrativeBuilder/Services/Integration/ImageTrendAdapter.swift`

## 🛠️ Development

### Project Structure
```
EMSNarrativeBuilder/
├── iOS/
│   ├── Models/           # Core Data entities
│   ├── Services/         # Business logic
│   │   ├── Audio/       # Recording
│   │   ├── Transcription/
│   │   ├── AI/          # Field extraction, narrative gen
│   │   ├── Persistence/ # Core Data
│   │   ├── Security/    # Biometrics, Keychain
│   │   └── Sync/        # Offline queue
│   ├── Views/           # SwiftUI screens
│   └── ViewModels/      # View logic
├── Backend/
│   ├── app/
│   │   ├── api/endpoints/   # FastAPI routes
│   │   ├── services/        # Business logic
│   │   │   ├── transcription/
│   │   │   ├── extraction/
│   │   │   ├── narrative/
│   │   │   └── quality/
│   │   ├── models/          # Pydantic schemas
│   │   └── core/            # Config, database
│   └── docker/              # Docker configs
├── Examples/            # Sample data
└── Docs/               # Documentation
```

### Testing

**Backend**:
```bash
cd Backend
pytest tests/ -v
```

**iOS**:
- Use Xcode Test navigator (⌘U)
- Preview sample data with `PersistenceController.preview`

## 📝 API Documentation

When backend is running, visit:
- Swagger UI: `http://localhost:8000/api/docs`
- ReDoc: `http://localhost:8000/api/redoc`

### Key Endpoints
- `POST /api/transcribe` - Transcribe audio (Whisper)
- `POST /api/extract-fields` - Extract structured data
- `POST /api/generate-narrative` - Generate narrative
- `POST /api/quality-check` - Quality validation

## 🤝 Contributing

This is a production-ready reference implementation. For agency-specific deployments:
1. Fork repository
2. Configure for your agency's needs
3. Update ImageTrend integration
4. Customize templates and workflows
5. Conduct security audit
6. Deploy to HIPAA-compliant infrastructure

## ⚖️ License

Proprietary - For authorized EMS agencies only.
Contact your administrator for licensing information.

## 🆘 Support

For issues, questions, or feature requests:
- Technical support: Create GitHub issue
- Security concerns: Contact security@emsnarrative.com
- Agency deployment: Contact sales@emsnarrative.com

## ⚠️ Disclaimer

**MEDICAL DISCLAIMER**: This software is a documentation tool only. It does not provide medical advice, diagnosis, or treatment. All narratives must be reviewed by qualified EMS personnel before submission. The AI-generated content is a starting point and requires clinical validation.

**REGULATORY**: Ensure compliance with local/state EMS documentation requirements, HIPAA, and applicable regulations before deployment.

## 🙏 Acknowledgments

Built with:
- [FastAPI](https://fastapi.tiangolo.com/) - Modern Python web framework
- [OpenAI Whisper](https://openai.com/research/whisper) - Speech recognition
- [Anthropic Claude](https://www.anthropic.com/) - AI assistant
- [SwiftUI](https://developer.apple.com/xcode/swiftui/) - iOS UI framework
- [Core Data](https://developer.apple.com/documentation/coredata) - Persistence

---

**Version**: 1.0.0
**Last Updated**: January 2026
**Maintained by**: EMS Narrative Builder Team
