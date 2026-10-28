import 'package:flutter/material.dart';
import '../controllers/auth_controller.dart';
import 'auth_form.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key, required this.controller});
  final AuthController controller;
  @override
  Widget build(BuildContext context) =>
      AuthForm(controller: controller, kind: AuthFormKind.login);
}
