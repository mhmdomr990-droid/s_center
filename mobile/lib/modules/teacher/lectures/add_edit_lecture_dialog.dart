import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../app/theme/app_colors.dart';
import '../../../data/models/lecture_model.dart';
import '../../../data/providers/api_client.dart';
import '../../../data/providers/teacher_provider.dart';
import '../../../data/services/upload_manager.dart';
import '../courses/teacher_courses_controller.dart';

/// نافذة «إضافة/تعديل محاضرة» للمعلم — مطابقة لنافذة الأدمن
/// (content_page.dart:_showLectureDialog) في الشكل والحقول والسلوك.
/// تُغلق نفسها تلقائياً بعد الرفع/الحفظ الناجح.
void showTeacherLectureDialog(
  BuildContext context,
  TeacherCoursesController ctrl, {
  required int courseId,
  LectureModel? lecture,
}) {
  const allowedVideoExts = ['mp4', 'webm', 'mov', 'mkv'];
  const maxUploadBytes = 2048 * 1024 * 1024;

  final isEdit = lecture != null;
  final existingType = lecture?.type ?? 'VIDEO';
  var selectedType = isEdit ? existingType : 'VIDEO';
  final titleCtrl = TextEditingController(text: lecture?.title ?? '');
  final urlCtrl = TextEditingController(text: lecture?.url ?? '');
  final contentCtrl = TextEditingController(text: lecture?.content ?? '');
  final sortCtrl =
      TextEditingController(text: '${lecture?.sortOrder ?? 0}');

  String? videoPath;
  Uint8List? videoBytes;
  String? videoName;
  double videoSize = 0;
  // محاضرة مصدر مختارة لإعادة الاستخدام — تُنسخ على الخادم عند الضغط «حفظ» فقط
  Map<String, dynamic>? reuseSource;
  String? pdfPath;
  Uint8List? pdfBytes;
  String? pdfName;
  double pdfSize = 0;
  var compressVideo = false;

  final existingUrlEmpty = (lecture?.url ?? '').isEmpty;
  // ملف مخزّن داخل الخادم (لا رابط) — يبقى صالحاً عند الحفظ دون رفع جديد
  bool hasStoredVideo() => isEdit && existingType == 'VIDEO' && existingUrlEmpty;
  bool hasStoredPdf() => isEdit && existingType == 'PDF' && existingUrlEmpty;

  void err(String msg) => Get.snackbar('خطأ', msg,
      backgroundColor: Colors.red, colorText: Colors.white);

  final um = Get.find<UploadManager>();
  showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) {
        Future<void> pickVideo() async {
          final result = await FilePicker.pickFiles(
              type: FileType.video, allowMultiple: false, withData: kIsWeb);
          final file = result?.files.single;
          if (file == null) return;
          final ext = file.name.split('.').last.toLowerCase();
          if (!allowedVideoExts.contains(ext)) {
            err('الصيغ المسموحة: mp4، webm، mov، mkv');
            return;
          }
          if (file.size > maxUploadBytes) {
            err('حجم الملف يتجاوز الحد الأقصى 2048MB');
            return;
          }
          setState(() {
            videoPath = file.path;
            videoBytes = kIsWeb ? file.bytes : null;
            videoName = file.name;
            videoSize = file.size.toDouble();
          });
        }

        Future<void> pickPdf() async {
          final result = await FilePicker.pickFiles(
              type: FileType.custom,
              allowedExtensions: ['pdf'],
              allowMultiple: false,
              withData: kIsWeb);
          final file = result?.files.single;
          if (file == null) return;
          if (file.name.split('.').last.toLowerCase() != 'pdf') {
            err('الصيغة المسموحة: pdf');
            return;
          }
          if (file.size > maxUploadBytes) {
            err('حجم الملف يتجاوز الحد الأقصى 2048MB');
            return;
          }
          setState(() {
            pdfPath = file.path;
            pdfBytes = kIsWeb ? file.bytes : null;
            pdfName = file.name;
            pdfSize = file.size.toDouble();
            urlCtrl.clear();
          });
        }

        Future<void> submit() async {
          final title = titleCtrl.text.trim();
          final url = urlCtrl.text.trim();
          final content = contentCtrl.text.trim();
          final sortOrder = int.tryParse(sortCtrl.text.trim());

          // إعادة استخدام محاضرة سابقة: لا يُرسل شيء للخادم قبل «حفظ»
          // — عند الحفظ فقط يُنسخ المصدر داخل هذه المادة (بلا ملف/نوع)
          if (reuseSource != null) {
            final sortText = sortCtrl.text.trim();
            final reuseSort = (sortText.isEmpty || sortText == '0')
                ? null
                : int.tryParse(sortText);
            final ok = await ctrl.reuseLecture(
              courseId,
              (reuseSource!['id'] as num).toInt(),
              title: title, // فارغ = الخادم يأخذ عنوان المصدر
              sortOrder: reuseSort,
            );
            if (ok && dialogContext.mounted) {
              Navigator.of(dialogContext).pop();
            }
            return;
          }

          if (title.isEmpty) {
            err('أدخل عنوان المحاضرة');
            return;
          }
          if (selectedType == 'PDF') {
            final hasFile = pdfPath != null;
            final hasUrl = url.isNotEmpty;
            if (!hasFile && !hasUrl && !hasStoredPdf()) {
              err('ارفع ملف PDF أو أدخل رابط الملف');
              return;
            }
          }
          if (selectedType == 'VIDEO' && videoPath == null && !hasStoredVideo()) {
            err(isEdit
                ? 'اختر ملف الفيديو لاستبدال الملف الحالي'
                : 'اختر ملف الفيديو');
            return;
          }

          // الملف يُرسل في حقل `video` — الفيديو دائماً، وPDF عند غياب الرابط
          final sendFile = selectedType == 'VIDEO'
              ? videoPath != null
              : (selectedType == 'PDF' && url.isEmpty && pdfPath != null);

          final bool ok;
          if (isEdit) {
            ok = await ctrl.updateLecture(
              lecture.id,
              courseId,
              title: title,
              type: selectedType,
              url: selectedType == 'TEXT'
                  ? null
                  : (url.isNotEmpty ? url : null),
              content: selectedType == 'TEXT'
                  ? (content.isNotEmpty ? content : null)
                  : null,
              sortOrder: sortOrder,
              compress: compressVideo,
              videoFilePath: sendFile
                  ? (selectedType == 'VIDEO' ? videoPath : pdfPath)
                  : null,
              fileBytes: sendFile
                  ? (selectedType == 'VIDEO' ? videoBytes : pdfBytes)
                  : null,
              fileName: sendFile
                  ? (selectedType == 'VIDEO' ? videoName : pdfName)
                  : null,
            );
          } else {
            ok = await ctrl.createLecture(
              courseId,
              title: title,
              type: selectedType,
              url: url.isNotEmpty ? url : null,
              content: content.isNotEmpty ? content : null,
              sortOrder: sortOrder,
              compress: compressVideo,
              videoFilePath: sendFile
                  ? (selectedType == 'VIDEO' ? videoPath : pdfPath)
                  : null,
              fileBytes: sendFile
                  ? (selectedType == 'VIDEO' ? videoBytes : pdfBytes)
                  : null,
              fileName: sendFile
                  ? (selectedType == 'VIDEO' ? videoName : pdfName)
                  : null,
            );
          }
          if (ok && dialogContext.mounted) {
            Navigator.of(dialogContext).pop();
          }
        }

        // إعادة استخدام محاضرة سابقة: الاختيار يُحفظ محلياً فقط —
        // النسخ على الخادم يحدث عند الضغط «حفظ» (submit أعلاه)
        Future<void> openReusePicker() async {
          final picked = await showModalBottomSheet<Map<String, dynamic>>(
            context: dialogContext,
            backgroundColor: AppColors.courseCard,
            isScrollControlled: true,
            shape: const RoundedRectangleBorder(
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            builder: (_) => const _ReusableLecturePicker(),
          );
          if (picked == null || !dialogContext.mounted) return;
          setState(() => reuseSource = picked);
        }

        Widget typeChip(String value, String label, IconData icon) {
          final sel = selectedType == value;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => selectedType = value),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: sel
                      ? AppColors.primary.withValues(alpha: 0.1)
                      : AppColors.courseCard,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: sel ? AppColors.primary : AppColors.cardBorder,
                    width: sel ? 2 : 1,
                  ),
                ),
                child: Column(
                  children: [
                    Icon(icon,
                        color:
                            sel ? AppColors.primary : AppColors.textSecondary,
                        size: 22),
                    const SizedBox(height: 4),
                    Text(label,
                        style: TextStyle(
                          color:
                              sel ? AppColors.primary : AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        )),
                  ],
                ),
              ),
            ),
          );
        }

        Widget pickButton(String label, VoidCallback onPressed) {
          return SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: onPressed,
              icon: const Icon(Icons.upload_file),
              label: Text(label),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 13),
                side: const BorderSide(color: AppColors.primary),
                foregroundColor: AppColors.primary,
              ),
            ),
          );
        }

        Widget selectedFile(String name, double sizeBytes, IconData icon,
            Color color, VoidCallback onClear) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.courseCard,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.primary),
            ),
            child: Row(
              children: [
                Icon(icon, color: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary)),
                      Text(
                        '${(sizeBytes / (1024 * 1024)).toStringAsFixed(1)} MB • جاهز للرفع',
                        style: TextStyle(
                            fontSize: 12, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close, color: AppColors.textSecondary),
                  onPressed: onClear,
                ),
              ],
            ),
          );
        }

        final hintStyle =
            TextStyle(fontSize: 12, color: AppColors.textSecondary);

        return AlertDialog(
          title: Text(isEdit ? 'تعديل المحاضرة' : 'محاضرة جديدة'),
          content: SingleChildScrollView(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                        labelText: 'العنوان', border: OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      typeChip('VIDEO', 'فيديو', Icons.videocam),
                      const SizedBox(width: 8),
                      typeChip('PDF', 'PDF', Icons.picture_as_pdf),
                      const SizedBox(width: 8),
                      typeChip('TEXT', 'نص', Icons.article),
                    ],
                  ),
                  if (!isEdit)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: openReusePicker,
                        icon: const Icon(Icons.content_copy_rounded, size: 18),
                        label: Text(reuseSource == null
                            ? 'أو أعد استخدام محاضرة سابقة'
                            : 'تغيير المحاضرة المختارة'),
                      ),
                    ),
                  // معاينة الاختيار — لا نسخ للخادم إلا عند الضغط «حفظ»
                  if (!isEdit && reuseSource != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.primary),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.content_copy_rounded,
                              size: 16, color: AppColors.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('سيتم نسخ: ${reuseSource!['title'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13)),
                                Text(
                                  '${reuseSource!['course_name'] ?? ''} • '
                                  '${reuseSource!['type'] == 'VIDEO'
                                      ? 'فيديو'
                                      : reuseSource!['type'] == 'PDF'
                                          ? 'PDF'
                                          : 'نص'} — يُنفَّذ عند حفظ المحاضرة',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      fontSize: 11.5,
                                      color: AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            color: AppColors.textSecondary,
                            tooltip: 'إلغاء الاختيار',
                            onPressed: () => setState(() => reuseSource = null),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  if (selectedType == 'VIDEO') ...[
                    if (videoPath == null) ...[
                      pickButton('اختر ملف الفيديو', pickVideo),
                      const SizedBox(height: 6),
                      Text(
                        hasStoredVideo()
                            ? '✓ الفيديو الحالي محفوظ — يمكنك اختيار ملف جديد للاستبدال'
                            : 'الصيغ المسموحة: mp4، webm، mov، mkv — حتى 2048MB',
                        style: hintStyle,
                      ),
                    ] else
                      selectedFile(
                        videoName ??
                            videoPath!.split(RegExp(r'[/\\]')).last,
                        videoSize,
                        Icons.movie,
                        AppColors.primary,
                        () => setState(() {
                          videoPath = null;
                          videoBytes = null;
                          videoName = null;
                          videoSize = 0;
                        }),
                      ),
                    const SizedBox(height: 4),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(
                        'ضغط الفيديو قبل الرفع',
                        style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textPrimary),
                      ),
                      subtitle: Text(
                        'يقلل حجم الفيديو قبل الرفع (بلا حد أدنى للحجم)',
                        style: hintStyle,
                      ),
                      value: compressVideo,
                      activeThumbColor: AppColors.primary,
                      onChanged: (value) =>
                          setState(() => compressVideo = value),
                    ),
                  ] else if (selectedType == 'PDF') ...[
                    if (pdfPath == null) ...[
                      pickButton('اختر ملف PDF', pickPdf),
                      const SizedBox(height: 6),
                      Text(
                        hasStoredPdf()
                            ? '✓ الملف الحالي محفوظ — يمكنك اختيار ملف جديد للاستبدال'
                            : 'الصيغة المسموحة: pdf — حتى 2048MB',
                        style: hintStyle,
                      ),
                    ] else
                      selectedFile(
                        pdfName ?? pdfPath!.split(RegExp(r'[/\\]')).last,
                        pdfSize,
                        Icons.picture_as_pdf,
                        AppColors.error,
                        () => setState(() {
                          pdfPath = null;
                          pdfBytes = null;
                          pdfName = null;
                          pdfSize = 0;
                        }),
                      ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: urlCtrl,
                      keyboardType: TextInputType.url,
                      onChanged: (value) {
                        if (value.trim().isNotEmpty && pdfPath != null) {
                          setState(() {
                            pdfPath = null;
                            pdfBytes = null;
                            pdfName = null;
                            pdfSize = 0;
                          });
                        }
                      },
                      decoration: const InputDecoration(
                        labelText: 'أو رابط PDF (بدون رفع ملف)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ] else ...[
                    TextField(
                      controller: contentCtrl,
                      maxLines: 5,
                      decoration: const InputDecoration(
                          labelText: 'المحتوى النصي',
                          border: OutlineInputBorder()),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: sortCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'الترتيب (رقمي)',
                        border: OutlineInputBorder()),
                  ),
                  Obx(() {
                    final compressing = um.compressing.value;
                    final cp = um.compressProgress.value;
                    final eta = um.compressEta.value;
                    final up = um.progress.value;
                    final busy = ctrl.isSaving.value;
                    final willSendFile = selectedType == 'VIDEO'
                        ? (videoPath != null || videoBytes != null)
                        : (selectedType == 'PDF' &&
                            urlCtrl.text.trim().isEmpty &&
                            (pdfPath != null || pdfBytes != null));
                    if (!compressing && up <= 0 && !(busy && willSendFile)) {
                      return const SizedBox();
                    }
                    return Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Column(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: compressing
                                  ? (cp > 0 ? cp : null)
                                  : (up > 0 ? up : null),
                              minHeight: 8,
                              backgroundColor: AppColors.courseCard,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            compressing
                                ? (cp > 0
                                    ? 'جاري ضغط الفيديو... ${(cp * 100).toStringAsFixed(0)}%${eta > 0 ? ' — متبقٍ ${eta >= 60 ? '${(eta / 60).round()} د' : '$eta ث'}' : ''}'
                                    : 'جاري ضغط الفيديو...')
                                : (up > 0
                                    ? 'جاري الرفع... ${(up * 100).toStringAsFixed(0)}%'
                                    : 'جاري الرفع...'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                fontSize: 12.5,
                                color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ),
          actions: [
            Obx(() {
              final busy = ctrl.isSaving.value;
              return TextButton(
                onPressed: () {
                  if (busy) {
                    unawaited(um.cancel());
                  }
                  if (dialogContext.mounted) {
                    Navigator.of(dialogContext).pop();
                  }
                },
                child: const Text('إلغاء'),
              );
            }),
            Obx(() => ctrl.isSaving.value
                ? TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(),
                    child: const Text('إخفاء'),
                  )
                : const SizedBox.shrink()),
            Obx(() => TextButton(
                  onPressed: ctrl.isSaving.value ? null : submit,
                  child:
                      Text(ctrl.isSaving.value ? 'جارٍ الحفظ...' : 'حفظ'),
                )),
          ],
        );
      },
    ),
  );
}

/// قائمة محاضرات المعلم المنشورة (كل المواد) لاختيار واحدة لإعادة استخدامها.
/// تُعيد الخريطة الكاملة للمحاضرة المختارة عبر Navigator.pop.
class _ReusableLecturePicker extends StatefulWidget {
  const _ReusableLecturePicker();

  @override
  State<_ReusableLecturePicker> createState() => _ReusableLecturePickerState();
}

class _ReusableLecturePickerState extends State<_ReusableLecturePicker> {
  late final Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future =
        TeacherProvider(Get.find<ApiClient>()).reusableLectures().then((res) {
      final data = res.data['data'];
      if (data is List) {
        return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
      return <Map<String, dynamic>>[];
    });
  }

  static String _typeLabel(String type) => switch (type) {
        'VIDEO' => 'فيديو',
        'PDF' => 'PDF',
        _ => 'نص',
      };

  static IconData _typeIcon(String type) => switch (type) {
        'VIDEO' => Icons.videocam_outlined,
        'PDF' => Icons.picture_as_pdf_outlined,
        _ => Icons.article_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final caption = TextStyle(fontSize: 12, color: AppColors.textSecondary);
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.65,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('إعادة استخدام محاضرة سابقة',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary)),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    color: AppColors.textSecondary,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              Text(
                'تُنسخ المحاضرة وملفها إلى هذه المادة — بلا رفع جديد',
                style: caption,
              ),
              const SizedBox(height: 10),
              Expanded(
                child: FutureBuilder<List<Map<String, dynamic>>>(
                  future: _future,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snap.hasError) {
                      return Center(
                        child: Text('تعذّر تحميل المحاضرات السابقة',
                            style: caption),
                      );
                    }
                    final items = snap.data ?? const <Map<String, dynamic>>[];
                    if (items.isEmpty) {
                      return Center(
                        child: Text('لا توجد محاضرات منشورة سابقة',
                            style: caption),
                      );
                    }
                    return ListView.separated(
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (_, i) {
                        final l = items[i];
                        final type = '${l['type'] ?? ''}';
                        return Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => Navigator.of(context).pop(l),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 10),
                              decoration: BoxDecoration(
                                border:
                                    Border.all(color: AppColors.cardBorder),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Row(
                                children: [
                                  Icon(_typeIcon(type),
                                      color: AppColors.primary, size: 20),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text('${l['title'] ?? ''}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                                fontSize: 14,
                                                fontWeight: FontWeight.w600,
                                                color:
                                                    AppColors.textPrimary)),
                                        Text(
                                          '${l['course_name'] ?? ''}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: caption,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(_typeLabel(type), style: caption),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
