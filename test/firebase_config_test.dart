import 'package:dfresto_mobile/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Parse firebase config', () {
    const raw = '''
const firebaseConfig = {
  apiKey: "AIzaSyChMhExbc4TuR3qUe8w-myfiMEiCt5kC1Y",
  authDomain: "kode-741bc.firebaseapp.com",
  databaseURL: "https://kode-741bc-default-rtdb.asia-southeast1.firebasedatabase.app",
  projectId: "kode-741bc",
  storageBucket: "kode-741bc.firebasestorage.app",
  messagingSenderId: "966585396620",
  appId: "1:966585396620:web:a7b6548de5c9a82819faa9",
  measurementId: "G-19QR25E44Q"
};''';
    final parsed = FirebaseEndpointConfig.parseFromRawInput(raw);
    print('ProjectID: ${parsed.projectId}');
    print('APIKey: ${parsed.apiKey}');
    print('BaseUrl: ${parsed.firestoreBaseUrl}');
    
    expect(parsed.projectId, 'kode-741bc');
    expect(parsed.apiKey, 'AIzaSyChMhExbc4TuR3qUe8w-myfiMEiCt5kC1Y');
  });
}
