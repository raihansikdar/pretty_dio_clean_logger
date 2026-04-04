## 1.0.1

### Fixed
- Improved README to comply with pub.dev ASCII requirements
- Added proper LICENSE file for OSI approval recognition
- Updated pubspec.yaml with license field
- Moved test-only dependencies to dev_dependencies

---

## 1.0.0

# Changelog

All notable changes to this project will be documented in this file.

The format is based on Keep a Changelog (https://keepachangelog.com/en/1.0.0/),
and this project follows Semantic Versioning (https://semver.org/).

---

## [1.0.0] - 2026-04-04

### Initial Release

### Added
- Pretty formatted logging for Dio requests and responses
- Structured and readable log output with boxed layout
- Request logging (method, URL)
- Request headers logging
- Request body logging (Map, List, FormData)
- Response logging with status code and response time
- Response headers logging
- Pretty JSON formatting (Map & List)
- Error logging with detailed information
- Support for DioException handling
- Support for Uint8List (binary data) logging
- Custom log printer support
- Configurable options:
  - request
  - requestHeader
  - requestBody
  - responseHeader
  - responseBody
  - error
  - compact
  - maxWidth
  - enabled
- Filter system to control which logs should be printed
- Compact mode for inline JSON printing
- Chunked printing for large responses
- Clean and consistent log formatting

### Technical
- Built as a Dio Interceptor
- Optimized for Flutter debug logging
- Minimal performance overhead
- Fully testable structure

---