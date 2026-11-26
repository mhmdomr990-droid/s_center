import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../data/providers/admin_provider.dart';
import '../../../data/providers/api_client.dart';
import '../../../data/providers/api_exception.dart';
import 'teachers_controller.dart';

class TeacherDetailController extends GetxController {
  final AdminProvider _provider;
  final isLoading = true.obs;
  final busy = false.obs;
  final teacher = Rxn<Map<String, dynamic>>();
  final courses = <Map<String, dynamic>>[].obs;
  final payouts = <Map<String, dynamic>>[].obs;

  late final int teacherId;

  final amountCtrl = TextEditingController();
  final noteCtrl = TextEditingController();
  // تعديل بيانات المعلم (اسم/اسم مستخدم/كلمة مرور)
  final editNameCtrl = TextEditingController();
  final editUsernameCtrl = TextEditingController();
  final editPasswordCtrl = TextEditingController();

  TeacherDetailController() : _provider = AdminProvider(Get.find<ApiClient>());

  @override
  void onInit() {
    super.onInit();
    teacherId = (Get.arguments as Map)['teacherId'] as int;
    load();
  }

  @override
  void onClose() {
    amountCtrl.dispose();
    noteCtrl.dispose();
    editNameCtrl.dispose();
    editUsernameCtrl.dispose();
    editPasswordCtrl.dispose();
    super.onClose();
  }

  Future<void> load() async {
    isLoading.value = true;
    try {
      final response = await _provider.teacherById(teacherId);
      final data = Map<String, dynamic>.from(response.data['data']);
      teacher.value = data;
      courses.assignAll(List<Map<String, dynamic>>.from(
          ((data['courses'] ?? []) as List).map((e) => Map<String, dynamic>.from(e))));
      payouts.assignAll(List<Map<String, dynamic>>.from(
          ((data['payouts'] ?? []) as List).map((e) => Map<String, dynamic>.from(e))));
    } catch (_) {
      Get.snackbar('خطأ', 'تعذّر تحميل بيانات المعلم',
          backgroundColor: Colors.red, colorText: Colors.white);
    } finally {
      isLoading.value = false;
    }
  }

  // ─── تعديل بيانات المعلم (الاسم/اسم المستخدم/كلمة المرور) ───
  Future<void> editTeacher() async {
    final t = teacher.value;
    if (t == null) return;

    editNameCtrl.text = '${t['full_name'] ?? ''}';
    editUsernameCtrl.text = '${t['username'] ?? ''}';
    editPasswordCtrl.clear();

    final confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: const Text('تعديل بيانات المعلم'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: editNameCtrl,
                decoration: const InputDecoration(
                  labelText: 'الاسم الكامل *',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: editUsernameCtrl,
                keyboardType: TextInputType.text,
                decoration: const InputDecoration(
                  labelText: 'اسم المستخدم',
                  helperText: '3–30 حرفاً لاتينياً صغيراً/أرقام/شرطة سفلية',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: editPasswordCtrl,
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
          TextButton(onPressed: () => Get.back(result: true), child: const Text('حفظ')),
        ],
      ),
      barrierDismissible: true,
    );
    if (confirmed != true) return;

    final name = editNameCtrl.text.trim();
    if (name.length < 2) {
      Get.snackbar('خطأ', 'الاسم الكامل يجب أن يتجاوز حرفين',
          backgroundColor: Colors.red, colorText: Colors.white);
      return;
    }
    final currentUsername = '${t['username'] ?? ''}';
    final username = editUsernameCtrl.text.trim().toLowerCase();
    final usernameChanged = username.isNotEmpty && username != currentUsername;
    if (usernameChanged &&
        !RegExp(r'^[a-z0-9_]{3,30}$').hasMatch(username)) {
      Get.snackbar('خطأ',
          'اسم المستخدم: 3–30 حرفاً لاتينياً صغيراً/أرقام/شرطة سفلية',
          backgroundColor: Colors.red, colorText: Colors.white);
      return;
    }
    final password = editPasswordCtrl.text;
    if (password.isNotEmpty && password.length < 8) {
      Get.snackbar('خطأ', 'كلمة المرور يجب أن تكون 8 أحرف على الأقل',
          backgroundColor: Colors.red, colorText: Colors.white);
      return;
    }

    busy.value = true;
    try {
      await _provider.updateTeacher(
        teacherId,
        fullName: name,
        username: usernameChanged ? username : null,
        password: password.isNotEmpty ? password : null,
      );
      Get.snackbar('تم', 'تم تحديث بيانات المعلم',
          backgroundColor: Colors.green, colorText: Colors.white);
      await load();
      if (Get.isRegistered<TeachersController>()) {
        await Get.find<TeachersController>().load();
      }
    } catch (e) {
      final status = e is DioException ? e.response?.statusCode : null;
      Get.snackbar(
          'خطأ',
          status == 409
              ? 'اسم المستخدم مستخدم مسبقاً'
              : apiErrorMessage(e, fallback: 'تعذّر تحديث بيانات المعلم'),
          backgroundColor: Colors.red,
          colorText: Colors.white);
    } finally {
      busy.value = false;
    }
  }

  Future<void> deleteTeacher() async {
    final t = teacher.value;
    if (t == null) return;
    final confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: const Text('حذف المعلم نهائياً'),
        content: Text(
            'سيتم حذف حساب ${t['full_name']} نهائياً مع:\n'
            '• كل دوراته (${courses.length}) ومحاضراتها وملفات الفيديو\n'
            '• مشتريات الطلاب في هذه الدورات\n'
            '• سجل دفعاته\n\n'
            'لا يمكن التراجع عن هذا الإجراء.'),
        actions: [
          TextButton(
              onPressed: () => Get.back(result: false),
              child: const Text('إلغاء')),
          TextButton(
            onPressed: () => Get.back(result: true),
            child: const Text('حذف نهائي',
                style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
      barrierDismissible: true,
    );
    if (confirmed != true) return;

    busy.value = true;
    try {
      await _provider.deleteTeacher(teacherId);
      if (Get.isRegistered<TeachersController>()) {
        await Get.find<TeachersController>().load();
      }
      busy.value = false;
      Get.back();
      Get.snackbar('تم', 'تم حذف حساب المعلم نهائياً',
          backgroundColor: Colors.green, colorText: Colors.white);
    } catch (e) {
      Get.snackbar('خطأ', apiErrorMessage(e, fallback: 'تعذّر حذف المعلم'),
          backgroundColor: Colors.red, colorText: Colors.white);
    } finally {
      busy.value = false;
    }
  }

  Future<void> addPayout() async {
    amountCtrl.clear();
    noteCtrl.clear();
    final confirmed = await Get.dialog<bool>(
      AlertDialog(
        title: const Text('تسجيل دفعة للمعلم'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'المبلغ (SYP)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'ملاحظة (اختياري)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Get.back(result: false), child: const Text('إلغاء')),
          TextButton(onPressed: () => Get.back(result: true), child: const Text('تسجيل')),
        ],
      ),
      barrierDismissible: true,
    );
    if (confirmed != true) return;

    final amount = amountCtrl.text.trim();
    if (amount.isEmpty || double.tryParse(amount) == null || double.parse(amount) <= 0) {
      Get.snackbar('خطأ', 'أدخل مبلغاً صحيحاً', backgroundColor: Colors.red, colorText: Colors.white);
      return;
    }

    busy.value = true;
    try {
      await _provider.createTeacherPayout(teacherId,
          amount: amount, note: noteCtrl.text.trim());
      Get.snackbar('تم', 'تم تسجيل الدفعة', backgroundColor: Colors.green, colorText: Colors.white);
      await load();
    } catch (_) {
      Get.snackbar('خطأ', 'فشل تسجيل الدفعة', backgroundColor: Colors.red, colorText: Colors.white);
    } finally {
      busy.value = false;
    }
  }
}
