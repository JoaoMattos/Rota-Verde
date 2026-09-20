import 'package:flutter/material.dart';

/// Tokens de cores oficiais do Rota Verde.
///
/// Espelha diretamente as variáveis e paleta utilizadas na versão Web
/// (`frontend/css/styles.css` e componentes Tailwind).
class AppColors {
  AppColors._();

  // --- Paleta Primária (Verde Rota Verde) ---
  /// Verde principal (Tailwind green-600: #16a34a)
  static const Color primary = Color(0xFF16A34A);

  /// Verde vibrante / hover (Tailwind green-500: #22c55e)
  static const Color primaryLight = Color(0xFF22C55E);

  /// Verde fundo suave (Tailwind green-100: #dcfce7)
  static const Color primaryBackground = Color(0xFFDCFCE7);

  /// Verde escuro para texto/destaque (Tailwind green-800: #166534)
  static const Color primaryDark = Color(0xFF166534);

  // --- Paleta Secundária / Ações (Azul) ---
  /// Azul padrão (Tailwind blue-500: #3b82f6)
  static const Color secondary = Color(0xFF3B82F6);

  /// Azul fundo suave / tags (Tailwind blue-100: #dbeafe)
  static const Color secondaryLight = Color(0xFFDBEAFE);

  /// Azul escuro / texto de ação (Tailwind blue-800: #1e40af)
  static const Color secondaryDark = Color(0xFF1E40AF);

  // --- Neutros & Superfícies ---
  /// Fundo global do aplicativo (espelho de #f0f2f5 da web)
  static const Color background = Color(0xFFF0F2F5);

  /// Fundo secundário / cartões cinzas (Tailwind gray-100: #f3f4f6)
  static const Color backgroundAlt = Color(0xFFF3F4F6);

  /// Superfície padrão de cards e modais (Branco)
  static const Color surface = Color(0xFFFFFFFF);

  /// Superfície escura para modo dark
  static const Color surfaceDark = Color(0xFF1F2937);

  /// Fundo escuro para modo dark
  static const Color backgroundDark = Color(0xFF111827);

  // --- Tipografia & Textos ---
  /// Texto primário de alto contraste (Tailwind gray-900: #111827)
  static const Color textPrimary = Color(0xFF111827);

  /// Texto secundário e corpo (Tailwind gray-700: #374151)
  static const Color textSecondary = Color(0xFF374151);

  /// Texto atenuado / legendas / placeholders (Tailwind gray-500: #6b7280)
  static const Color textMuted = Color(0xFF6B7280);

  /// Texto sobre superfícies escuras
  static const Color textLight = Color(0xFFF9FAFB);

  // --- Bordas e Divisores ---
  /// Borda padrão (Tailwind gray-200: #e5e7eb)
  static const Color border = Color(0xFFE5E7EB);

  /// Borda de maior contraste (Tailwind gray-300: #d1d5db)
  static const Color borderDark = Color(0xFFD1D5DB);

  // --- Feedback & Status ---
  /// Sucesso / Concluído (Tailwind green-500: #22c55e)
  static const Color success = Color(0xFF22C55E);

  /// Alerta / Pendente (Tailwind yellow-500: #eab308)
  static const Color warning = Color(0xFFEAB308);

  /// Fundo de alerta (Tailwind yellow-100: #fef9c3)
  static const Color warningBackground = Color(0xFFFEF9C3);

  /// Texto de alerta (Tailwind yellow-800: #854d0e)
  static const Color warningText = Color(0xFF854D0E);

  /// Erro / Cancelado (Tailwind red-500: #ef4444)
  static const Color error = Color(0xFFEF4444);

  /// Fundo de erro (Tailwind red-100: #fee2e2)
  static const Color errorBackground = Color(0xFFFEE2E2);

  /// Info / Dica (Tailwind blue-500: #3b82f6)
  static const Color info = Color(0xFF3B82F6);
}
