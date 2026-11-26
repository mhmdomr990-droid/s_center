import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../data/providers/admin_provider.dart';
import '../../data/providers/api_exception.dart';
import 'teachers/teachers_controller.dart';

/// حوار «تعديل بيانات المعلم» المشترك — يُستخدم من:
///  • صفحة تفاصيل المعلم (TeacherDetailController.editTeacher)
///  • ورقة إجراءات حساب المعلم في صفحة المستخدمين (UserDetailController)
///
/// PATCH /api/admin/teachers/:id — جزئي: الحقول الفارغة/غير المرسلة تبقى كما هي.
/// يعيد true عند نجاح التحديث (التحديث لصفحة العرض مسؤولية المتصل).
Future<bool> editTeacherDialog({
  required int teacherId,
  required Map<String, dynamic> teacher,
  required AdminProvider provider,
}) async {
  final nameCtrl = TextEditingController(text: '${teacher['full_name'] ?? ''}');
  final usernameCtrl =
      TextEditingController(text: '${teacher['username'] ?? ''}');
  final passwordCtrl = TextEditingController();

  try {
    final confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: const Text('تعديل بيانات المعلم'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'الاسم الكامل *',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: usernameCtrl,
                keyboardType: TextInputType.text,
                decoration: const InputDecoration(
                  labelText: 'اسم المستخدم',
                  helperText: '3–30 حرفاً لاتينياً صغيراً/أرقام/شرطة سفلية',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: passwordCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'كلمة مرور جديدة (اختياري)',
                  helperText: 'اتركها فارغة للإبقاء على الكلمة الحالية',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Get.back(result: false),
              child: const Text('إلغاء')),
          TextButton(
              onPressed: () => Get.back(result: true), child: const Text('حفظ')),
        ],
      ),
      barrierDismissible: true,
    );
    if (confirmed != true) return false;

    final name = nameCtrl.text.trim();
    if (name.length < 2) {
      Get.snackbar('خطأ', 'الاسم الكامل يجب أن يتجاوز حرفين',
          backgroundColor: Colors.red, colorText: Colors.white);
      return false;
    }
    final currentUsername = '${teacher['username'] ?? ''}';
    final username = usernameCtrl.text.trim().toLowerCase();
    final usernameChanged = username.isNotEmpty && username != currentUsername;
    if (usernameChanged && !RegExp(r'^[a-z0-9_]{3,30}$').hasMatch(username)) {
      Get.snackbar('خطأ',
          'اسم المستخدم: 3–30 حرفاً لاتينياً صغيراً/أرقام/شرطة سفلية',
          backgroundColor: Colors.red,
          colorText: Colors.white);
      return false;
    }
    final password = passwordCtrl.text;
    if (password.isNotEmpty && password.length < 8) {
      Get.snackbar('خطأ', 'كلمة المرور يجب أن تكون 8 أحرف على الأقل',
          backgroundColor: Colors.red, colorText: Colors.white);
      return false;
    }

    try {
      await provider.updateTeacher(
        teacherId,
        fullName: name,
        username: usernameChanged ? username : null,
        password: password.isNotEmpty ? password : null,
      );
      Get.snackbar('تم', 'تم تحديث بيانات المعلم',
          backgroundColor: Colors.green, colorText: Colors.white);
      if (Get.isRegistered<TeachersController>()) {
        await Get.find<TeachersController>().load();
      }
      return true;
    } catch (e) {
      final status = e is DioException ? e.response?.statusCode : null;
      Get.snackbar(
          'خطأ',
          status == 409
              ? 'اسم المستخدم مستخدم مسبقاً'
              : apiErrorMessage(e, fallback: 'تعذّر تحديث بيانات المعلم'),
          backgroundColor: Colors.red,
          colorText: Colors.white);
      return false;
    }
  } finally {
    nameCtrl.dispose();
    usernameCtrl.dispose();
    passwordCtrl.dispose();
  }
}