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

  /// Fundo verde para contêiner NO TEMA ESCURO (Tailwind green-950: #052e16).
  /// É o mesmo tom que a web usa em `dark:bg-green-950`.
  static const Color primaryDarkContainer = Color(0xFF052E16);

  // --- Paleta Secundária / Ações (Azul) ---
  /// Azul padrão (Tailwind blue-500: #3b82f6)
  static const Color secondary = Color(0xFF3B82F6);

  /// Azul fundo suave / tags (Tailwind blue-100: #dbeafe)
  static const Color secondaryLight = Color(0xFFDBEAFE);

  /// Azul escuro / texto de ação (Tailwind blue-800: #1e40af)
  static const Color secondaryDark = Color(0xFF1E40AF);

  /// Fundo azul para contêiner NO TEMA ESCURO (Tailwind blue-950: #172554).
  static const Color secondaryDarkContainer = Color(0xFF172554);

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

  /// Texto atenuado, legendas e marcadores (Tailwind gray-600: #4b5563).
  ///
  /// ERA gray-500 (#6b7280), como na web, e FALHA no contraste: medido em
  /// 20/09/2026, dá **4,31** sobre `background` (#f0f2f5), abaixo do mínimo
  /// 4,5 do WCAG AA. Passa raspando sobre card branco (4,83) e reprova
  /// exatamente onde mais texto de apoio aparece — sobre o fundo da tela.
  ///
  /// gray-600 dá 6,74 sobre o fundo e 7,56 sobre o card.
  ///
  /// Isto é uma divergência consciente da web, que segue com gray-500 e com
  /// o mesmo problema. Quem for mexer no tema da web pode usar esta medida.
  static const Color textMuted = Color(0xFF4B5563);

  /// Texto sobre superfícies escuras
  static const Color textLight = Color(0xFFF9FAFB);

  /// Texto atenuado NO TEMA ESCURO (Tailwind gray-400: #9ca3af).
  ///
  /// `textMuted` (gray-500) existe para o tema claro e não serve aqui: sobre
  /// `backgroundDark` ele fica na fronteira do ilegível. A web faz o mesmo
  /// mapeamento, `text-gray-500` -> `dark:text-gray-400`.
  static const Color textMutedDark = Color(0xFF9CA3AF);

  // --- Bordas e Divisores ---
  /// Borda padrão (Tailwind gray-200: #e5e7eb)
  static const Color border = Color(0xFFE5E7EB);

  /// Borda de maior contraste no tema CLARO (Tailwind gray-300: #d1d5db).
  ///
  /// O nome engana e ficou por compatibilidade: "Dark" aqui é a intensidade
  /// da borda, não o tema. A borda do tema escuro é `borderDarkMode`.
  static const Color borderDark = Color(0xFFD1D5DB);

  /// Borda no TEMA ESCURO (Tailwind gray-700: #374151), como na web.
  static const Color borderDarkMode = Color(0xFF374151);

  // --- Feedback & Status ---
  /// Sucesso / Concluído (Tailwind green-500: #22c55e)
  static const Color success = Color(0xFF22C55E);

  /// Alerta / Pendente (Tailwind yellow-500: #eab308)
  static const Color warning = Color(0xFFEAB308);

  /// Fundo de alerta (Tailwind yellow-100: #fef9c3)
  static const Color warningBackground = Color(0xFFFEF9C3);

  /// Texto de alerta (Tailwind yellow-800: #854d0e)
  static const Color warningText = Color(0xFF854D0E);

  /// Fundo de alerta NO TEMA ESCURO (Tailwind yellow-950: #422006).
  static const Color warningBackgroundDark = Color(0xFF422006);

  /// Texto de alerta NO TEMA ESCURO (Tailwind yellow-300: #fde047).
  static const Color warningTextDark = Color(0xFFFDE047);

  /// Erro / Cancelado (Tailwind red-500: #ef4444)
  static const Color error = Color(0xFFEF4444);

  /// Fundo de erro (Tailwind red-100: #fee2e2)
  static const Color errorBackground = Color(0xFFFEE2E2);

  /// Info / Dica (Tailwind blue-500: #3b82f6)
  static const Color info = Color(0xFF3B82F6);
}
