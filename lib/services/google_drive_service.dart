import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'file_bytes_stub.dart' if (dart.library.io) 'file_bytes_io.dart';
import 'native_bridge.dart';

class GoogleDriveService {
  GoogleDriveService._();

  static const String driveScope = 'https://www.googleapis.com/auth/drive.file';
  static const List<String> _scopes = [driveScope];

  // Android OAuth Client ID registered in Google Cloud project "Ri Cap 2027"
  static const String androidClientId =
      '300656989038-s38ci9qhd3rls5fj77h7pq1p5v8m6ibb.apps.googleusercontent.com';

  // Web application OAuth Client ID required as serverClientId by google_sign_in 7.x on Android
  static const String serverClientId =
      '300656989038-dck82cha6pmsppaap6a515vtcb1igns3.apps.googleusercontent.com';

  static bool _initialized = false;
  static String? _iosConfigError;
  static GoogleSignInAccount? _account;

  static GoogleSignInAccount? get currentAccount => _account;
  static String? get currentEmail => _account?.email;
  static bool get isSignedIn => _account != null;

  static Future<bool> _checkIosReady() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return true;
    final cfg = await DuvansiNativeBridge.getIosGoogleSignInConfig();
    if (cfg.clientId.isEmpty || !cfg.hasUrlScheme) {
      _iosConfigError =
          'Bản iOS chưa được gắn iOS OAuth Client ID (com.duvansi.duvansi) nên tạm khóa để tránh văng app. Tạo 1 client loại iOS trong Google Cloud "Ri Cap 2027" rồi gửi ID để mình gắn vào nhé.';
      return false;
    }
    _iosConfigError = null;
    return true;
  }

  static Future<void> ensureInitialized() async {
    if (_initialized || kIsWeb) return;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final ready = await _checkIosReady();
      if (!ready) return;
      final cfg = await DuvansiNativeBridge.getIosGoogleSignInConfig();
      await GoogleSignIn.instance.initialize(
        clientId: cfg.clientId,
        serverClientId: serverClientId,
      );
    } else {
      await GoogleSignIn.instance.initialize(serverClientId: serverClientId);
    }
    _initialized = true;
    try {
      final silent = GoogleSignIn.instance.attemptLightweightAuthentication();
      if (silent != null) {
        _account = await silent;
      }
    } catch (_) {
      // User will sign in interactively when tapping "Liên kết Google Drive"
    }
  }

  static Future<GoogleSignInAccount?> signInInteractive() async {
    if (kIsWeb) return null;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      final ready = await _checkIosReady();
      if (!ready) {
        throw StateError(_iosConfigError ?? 'Chưa cấu hình Google Sign-In cho iOS.');
      }
    }
    await ensureInitialized();
    final account = await GoogleSignIn.instance.authenticate(scopeHint: _scopes);
    // Ensure Drive file scope is granted upfront
    await account.authorizationClient.authorizeScopes(_scopes);
    _account = account;
    return account;
  }

  static Future<void> signOut() async {
    if (kIsWeb) {
      _account = null;
      return;
    }
    if (!_initialized) {
      _account = null;
      return;
    }
    try {
      await GoogleSignIn.instance.signOut();
    } catch (_) {}
    _account = null;
  }

  static Future<Map<String, String>?> _authHeaders({bool prompt = false}) async {
    final acc = _account;
    if (acc == null) return null;
    try {
      return await acc.authorizationClient.authorizationHeaders(
        _scopes,
        promptIfNecessary: prompt,
      );
    } catch (_) {
      return null;
    }
  }

  /// Ensures `2027_Backup/` and `2027_Backup/photos/` exist in the user's Drive.
  static Future<(String rootId, String photosId)?> ensureBackupFolders(
    Map<String, String> headers,
  ) async {
    final rootId = await _findOrCreateFolder(headers, '2027_Backup', null);
    if (rootId == null) return null;
    final photosId = await _findOrCreateFolder(headers, 'photos', rootId);
    if (photosId == null) return null;
    return (rootId, photosId);
  }

  static Future<String?> _findOrCreateFolder(
    Map<String, String> headers,
    String name,
    String? parentId,
  ) async {
    final parentClause = parentId == null ? "'root' in parents" : "'$parentId' in parents";
    final q =
        "name='$name' and mimeType='application/vnd.google-apps.folder' and $parentClause and trashed=false";
    final searchUri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'q': q,
      'fields': 'files(id,name)',
      'spaces': 'drive',
      'pageSize': '5',
    });
    final res = await http.get(searchUri, headers: headers);
    if (res.statusCode == 200) {
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final files = body['files'] as List<dynamic>? ?? [];
      if (files.isNotEmpty) {
        return (files.first as Map<String, dynamic>)['id'] as String?;
      }
    }

    final createUri = Uri.https('www.googleapis.com', '/drive/v3/files');
    final meta = <String, dynamic>{
      'name': name,
      'mimeType': 'application/vnd.google-apps.folder',
      if (parentId != null) 'parents': [parentId],
    };
    final createRes = await http.post(
      createUri,
      headers: {
        ...headers,
        'Content-Type': 'application/json; charset=UTF-8',
      },
      body: jsonEncode(meta),
    );
    if (createRes.statusCode >= 200 && createRes.statusCode < 300) {
      final created = jsonDecode(createRes.body) as Map<String, dynamic>;
      return created['id'] as String?;
    }
    return null;
  }

  static Future<String?> uploadPhotoBytes({
    required String localPath,
    required String fileName,
    required String photosFolderId,
    required Map<String, String> headers,
    String? existingFileId,
  }) async {
    final bytes = await readLocalFileBytes(localPath);
    if (bytes == null || bytes.isEmpty) return null;

    if (existingFileId != null && existingFileId.isNotEmpty) {
      // Update existing file content on Drive
      final uri = Uri.https(
        'www.googleapis.com',
        '/upload/drive/v3/files/$existingFileId',
        {'uploadType': 'media'},
      );
      final res = await http.patch(
        uri,
        headers: {...headers, 'Content-Type': 'image/jpeg'},
        body: bytes,
      );
      if (res.statusCode >= 200 && res.statusCode < 300) {
        return existingFileId;
      }
    }

    return _multipartUpload(
      headers: headers,
      metadata: {
        'name': fileName,
        'parents': [photosFolderId],
      },
      contentType: 'image/jpeg',
      bytes: bytes,
    );
  }

  static Future<String?> uploadManifestJson({
    required String jsonPayload,
    required String rootFolderId,
    required Map<String, String> headers,
  }) async {
    const fileName = 'journal_state.json';
    final q =
        "name='$fileName' and '$rootFolderId' in parents and trashed=false";
    final searchUri = Uri.https('www.googleapis.com', '/drive/v3/files', {
      'q': q,
      'fields': 'files(id,name)',
      'spaces': 'drive',
      'pageSize': '5',
    });
    String? existingId;
    final res = await http.get(searchUri, headers: headers);
    if (res.statusCode == 200) {
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      final files = body['files'] as List<dynamic>? ?? [];
      if (files.isNotEmpty) {
        existingId = (files.first as Map<String, dynamic>)['id'] as String?;
      }
    }

    final bytes = Uint8List.fromList(utf8.encode(jsonPayload));
    if (existingId != null) {
      final patchUri = Uri.https(
        'www.googleapis.com',
        '/upload/drive/v3/files/$existingId',
        {'uploadType': 'media'},
      );
      final patchRes = await http.patch(
        patchUri,
        headers: {...headers, 'Content-Type': 'application/json; charset=UTF-8'},
        body: bytes,
      );
      if (patchRes.statusCode >= 200 && patchRes.statusCode < 300) {
        return existingId;
      }
    }

    return _multipartUpload(
      headers: headers,
      metadata: {
        'name': fileName,
        'parents': [rootFolderId],
      },
      contentType: 'application/json; charset=UTF-8',
      bytes: bytes,
    );
  }

  static Future<String?> _multipartUpload({
    required Map<String, String> headers,
    required Map<String, dynamic> metadata,
    required String contentType,
    required Uint8List bytes,
  }) async {
    const boundary = 'ricap_drive_boundary_2027';
    final metaBytes = utf8.encode(
      '--$boundary\r\n'
      'Content-Type: application/json; charset=UTF-8\r\n\r\n'
      '${jsonEncode(metadata)}\r\n'
      '--$boundary\r\n'
      'Content-Type: $contentType\r\n\r\n',
    );
    final footerBytes = utf8.encode('\r\n--$boundary--\r\n');

    final payload = BytesBuilder(copy: false)
      ..add(metaBytes)
      ..add(bytes)
      ..add(footerBytes);

    final uri = Uri.https('www.googleapis.com', '/upload/drive/v3/files', {
      'uploadType': 'multipart',
      'fields': 'id,name',
    });
    final res = await http.post(
      uri,
      headers: {
        ...headers,
        'Content-Type': 'multipart/related; boundary=$boundary',
      },
      body: payload.takeBytes(),
    );
    if (res.statusCode >= 200 && res.statusCode < 300) {
      final created = jsonDecode(res.body) as Map<String, dynamic>;
      return created['id'] as String?;
    }
    return null;
  }

  static Future<Map<String, String>?> getAuthHeaders({bool prompt = true}) =>
      _authHeaders(prompt: prompt);
}
