import 'package:flutter/material.dart';

import 'package:get/get.dart';

import '../controllers/home_controller.dart';
import '../../../widgets/image_comparison_widget.dart';

class HomeView extends GetView<HomeController> {
  const HomeView({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Spot the Difference'),
        centerTitle: true,
        actions: [
          Obx(() => Row(
                children: [
                  const Padding(
                    padding: EdgeInsets.only(right: 8.0),
                    child: Text('API', style: TextStyle(fontSize: 12)),
                  ),
                  Switch(
                    value: controller.useApi.value,
                    onChanged: (v) => controller.useApi.value = v,
                  ),
                  const SizedBox(width: 8),
                  const Padding(
                    padding: EdgeInsets.only(right: 8.0),
                    child: Text('Hints', style: TextStyle(fontSize: 12)),
                  ),
                  Switch(
                    value: controller.showHints.value,
                    onChanged: (v) => controller.showHints.value = v,
                  ),
                ],
              )),
          const SizedBox(width: 8),
        ],
      ),
      body: Obx(() {
        if (controller.loading.value) {
          return const Center(child: CircularProgressIndicator());
        }

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12.0, vertical: 8.0),
              child: Row(
                children: [
                  // Theme selector
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: controller.selectedTheme.value,
                      items: controller.themes
                          .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) controller.selectedTheme.value = v;
                      },
                      decoration: const InputDecoration(labelText: 'Theme'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Difficulty selector
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: controller.selectedDifficulty.value,
                      items: controller.difficulties.keys
                          .map((d) => DropdownMenuItem(value: d, child: Text(d)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) controller.selectedDifficulty.value = v;
                      },
                      decoration: const InputDecoration(labelText: 'Difficulty'),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(8.0),
                child: Builder(
                  builder: (context) {
                    final left = controller.leftImage.value;
                    final right = controller.rightImage.value;
                    if (left != null && right == null) {
                      // Single image mode
                      return Center(
                        child: Image.memory(left, fit: BoxFit.contain),
                      );
                    }
                    return ImageComparisonWidget(
                      leftImage: left,
                      rightImage: right,
                      differences: controller.differences,
                      foundIndices: controller.found,
                      showHints: controller.showHints.value,
                      onTap: ({required isLeft, required localPos, required size}) {
                        controller.onTapImage(isLeft: isLeft, localPos: localPos, size: size);
                      },
                    );
                  },
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Found: ${controller.found.length} / ${controller.differences.length}') ,
                  Row(
                    children: [
                      // ElevatedButton.icon(
                      //   onPressed: () => controller.generateSingleImage(),
                      //   icon: const Icon(Icons.image),
                      //   label: const Text('Generate Image'),
                      // ),
                      ElevatedButton.icon(
                        onPressed: () => controller.generatePuzzle(),
                        icon: const Icon(Icons.auto_awesome),
                        label: const Text('Generate Game'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        );
      }),
    );
  }
}
