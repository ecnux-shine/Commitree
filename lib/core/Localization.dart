import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'AppPaths.dart';
import 'AppSettings.dart';

class LocalizationService {
  LocalizationService._();

  static final LocalizationService instance = LocalizationService._();

  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  final Map<String, Map<String, String>> _plugins =
      <String, Map<String, String>>{};

  static const Map<String, String> _zh = <String, String>{
    'Git Graph': '提交图',
    'commits': '次提交',
    'Branches': '分支',
    'Scroll to zoom · drag to pan': '滚轮缩放 · 拖拽平移',
    'Open a Git repository to see its commit tree': '打开 Git 仓库后可查看提交树',
    'No commits yet': '暂无提交',
    'Hash': '哈希',
    'Author': '作者',
    'Tags': '标签',
    'none': '无',
    'Changed files': '变更文件',
    'Changes': '变更',
    'Message': '提交信息',
    'file': '个文件',
    'files': '个文件',
    'Close': '关闭',
    '(no message)': '(无提交信息)',
    'remote HEAD': '远程 HEAD',
    '+ Upload theme': '+ 上传主题',
    'Directory': '目录',
    'Staging': '暂存区',
    'History': '历史',
    'Welcome!': '欢迎！',
    'Recent': '最近打开',
    'No recent repositories': '暂无最近仓库',
    'Open': '打开',
    'Delete': '删除',
    'Welcome to Commitree!': '欢迎使用 Commitree！',
    'Update .gitignore': '更新 .gitignore',
    'Checked files will be excluded by Git.': '勾选的文件将被 Git 忽略。',
    'Edit .gitignore in a new window': '在新窗口中编辑 .gitignore',
    'files ignored': '个文件被忽略',
    'Preparing files...': '正在准备文件…',
    '.gitignore preview': '.gitignore 预览',
    'Commit message': '提交信息',
    'Commit & Push': '提交并推送',
    'No changes': '没有变更',
    'Select All': '全选',
    'Push settings': '推送设置',
    'Choose the branch to push to': '选择要推送到的分支：',
    'Target branch': '目标分支',
    'Follow branch': '跟随当前分支',
    'Next': '下一步',
    'Back': '上一步',
    'Branch': '分支',
    'Username': '用户名',
    'Password': '密码',
    'Clear all': '清除全部',
    'Select all': '全选',
    'Create': '创建',
    'Name': '名称',
    'Parent directory': '上级目录',
    'Select a folder': '选择文件夹',
    'No branches available': '暂无分支',
    'No commits available': '暂无提交',
    'Fetch options': '获取选项',
    'New remote': '新建远程',
    'Git is not available': 'Git 不可用',
    'No Git repository is open': '未打开 Git 仓库',
    'No changes to display.': '没有可显示的变更。',
    'Unable to load this image.': '无法加载图片。',
    'Choose branches to track': '选择要跟踪的分支',
    'Import all tags from the remote': '导入远程的全部标签',
    'Only tags on the fetched branches': '仅获取分支上的标签',
    'Add a remote repository to this project.': '为该项目添加远程仓库。',
    'HEAD (detached)': 'HEAD（分离）',
    'Branch name': '分支名称',
    'New remote…': '新建远程…',
    'Error': '错误',
    'Warning': '警告',
    'OK': '确定',
    'Confirm': '确认',
    'Commits': '提交',
    'Commits will appear here.': '提交将显示在这里。',
    'Unable to load history': '无法加载历史',
    'Initialize Git in this folder to track changes.': '在该文件夹初始化 Git 以跟踪变更。',
    'Settings': '设置',
    'Options': '选项',
    'Git': 'Git',
    'About': '关于',
    'Language': '语言',
    'Interface language': '界面语言',
    'Theme': '主题',
    'Also synced with the Theme menu': '同时与标题栏 Theme 菜单同步',
    'Extensions': '拓展',
    'Extension set used by the workspace': '工作区启用的拓展',
    'Update': '更新',
    'Upload': '上传',
    'No extensions installed': '尚未安装拓展',
    'Git directory': 'Git 目录',
    'All git commands run through this executable': '所有 Git 命令都通过该程序执行',
    'Browse': '浏览',
    'Rescan': '重新扫描',
    'Scanning for Git…': '正在扫描 Git…',
    'Checking Git executable…': '正在校验 Git…',
    'Install Git from the official site, then rescan:': '请先安装 Git，然后重新扫描：',
    'Open download page': '打开下载页面',
    'User name': '用户名',
    'Email': '邮箱',
    'Save': '保存',
    'Cancel': '取消',
    'Apply': '应用',
    'Applying…': '正在应用…',
    'Version': '版本',
    'Commit': '提交',
    'Date': '日期',
    'Dart': 'Dart',
    'Flutter': 'Flutter',
    'Window Manager': '窗口管理库',
    'Terminal': '终端库',
    'OS': '操作系统',
    'Refresh': '刷新',
    'Check for updates': '检查更新',
    'Plugin': '插件',
    'Setting': '设置',
    '+ More': '+ 更多',
    '+ Update theme': '+ 更新主题',
    'File': '文件',
    'Edit': '编辑',
    'Remote': '远程',
    'New Repository': '新建仓库',
    'Open Folder': '打开文件夹',
    'Clone Repository': '克隆仓库',
    'Close Project': '关闭项目',
    'Exit': '退出',
    'New branch': '新建分支',
    'Commit amend': '修改提交',
    'Restore': '还原',
    'Rebase': '变基',
    'Interactive rebase': '交互式变基',
    'Cherry pick': '拣选',
    'Merge': '合并',
    'Revert': '撤销',
    'Reset': '重置',
    'Move branch': '移动分支',
    'Add remote': '添加远程',
    'Fetch': '获取',
    'Pull': '拉取',
    'Push': '推送',
    'Force push': '强制推送',
    'Sync tags': '同步标签',
    'Git not found on this machine.': '未在本机找到 Git。',
    'Git executable not found.': '未找到 Git 程序。',
    'Loading…': '加载中…',
    'Checking…': '检查中…',
    'Select a valid Git executable.': '请选择有效的 Git 程序。',
    'This executable is not Git. Select git.exe.': '该程序不是 Git，请选择 git.exe。',
    'Unable to check for updates.': '无法检查更新。',
    'You are up to date (latest %s).': '已是最新版本（%s）。',
    'Got it': '知道了',
    'Skip this version': '跳过该版本',
    'Update now': '立即更新',
    'Update available': '发现新版本',
    'No release notes were provided for this version.': '该版本没有提供更新说明。',
  };

  List<String> get languageNames => <String>[
    'English',
    'Chinese (Simplified)',
    ..._plugins.keys,
  ];

  String t(String key) {
    final String language = AppSettings.instance.language.value;
    final Map<String, String>? plugin = _plugins[language];
    if (plugin != null && plugin[key] != null) return plugin[key]!;
    if (language == 'Chinese (Simplified)') return _zh[key] ?? key;
    return key;
  }

  Future<void> load() async {
    _plugins.clear();
    final Directory dir = AppPaths.pluginsDir();
    if (dir.existsSync()) {
      for (final FileSystemEntity entity in dir.listSync()) {
        final File? file = entity is File
            ? entity
            : entity is Directory
            ? File(
                <String>[
                  entity.path,
                  'plugin.json',
                ].join(Platform.pathSeparator),
              )
            : null;
        if (file == null || !file.existsSync()) continue;
        if (!file.path.toLowerCase().endsWith('.json')) continue;
        try {
          final Object? decoded = jsonDecode(await file.readAsString());
          if (decoded is! Map<String, dynamic>) continue;
          if (decoded['type'] != 'language') continue;
          final String? name = decoded['name'] as String?;
          final Object? strings = decoded['strings'];
          if (name == null || strings is! Map<String, dynamic>) continue;
          _plugins[name] = strings.map(
            (String key, Object? value) =>
                MapEntry<String, String>(key, '$value'),
          );
        } catch (_) {
        }
      }
    }
    revision.value++;
  }
}
