import 'package:flutter/material.dart';
import 'marketplace.dart' show Marketplace;

void main() => runApp(const OtherApp());

class OtherApp extends StatelessWidget {
  const OtherApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
      title: 'OtherApp',
      theme: ThemeData(colorSchemeSeed: Colors.blue),
      home: const Marketplace(employerOnly: true));
}
