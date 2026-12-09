import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

@JS('chondrobinduRunOcr')
external JSPromise<JSString> _jsRunOcr(JSString dataUrl);

Future<String> recognizeTextFromImageBytes(Uint8List imageBytes) async {
  final base64Str = base64Encode(imageBytes);
  final dataUrl = 'data:image/jpeg;base64,$base64Str';
  final jsResult = await _jsRunOcr(dataUrl.toJS).toDart;
  return jsResult.toDart.trim();
}
