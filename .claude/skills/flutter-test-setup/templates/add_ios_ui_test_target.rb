# Patrol iOS RunnerUITests 타깃을 Xcode GUI 없이 추가한다.
# 근거: patrol 공식 문서 iOS setup + ~/.pub-cache/hosted/pub.dev/patrol-<ver>/example/ios
#
# 사용법 (Flutter 프로젝트 루트에서):
#   ruby add_ios_ui_test_target.rb <ios bundle id>
#   예) ruby add_ios_ui_test_target.rb com.example.attendanceApp
#
# 필요: xcodeproj gem (CocoaPods 설치 시 함께 들어온다. 없으면 `gem install xcodeproj`)
# 다시 실행해도 안전하다(RunnerUITests 타깃이 있으면 아무것도 하지 않는다).
require 'xcodeproj'
require 'fileutils'

bundle_id = ARGV[0] or abort('usage: ruby add_ios_ui_test_target.rb <ios bundle id>')
ios_dir = File.expand_path('ios')
project_path = File.join(ios_dir, 'Runner.xcodeproj')
abort("#{project_path} 없음. Flutter 프로젝트 루트에서 실행한다.") unless File.directory?(project_path)

NAME = 'RunnerUITests'
project = Xcodeproj::Project.open(project_path)
if project.targets.any? { |t| t.name == NAME }
  puts "#{NAME} 타깃이 이미 있다. 종료."
  exit 0
end

runner = project.targets.find { |t| t.name == 'Runner' } or abort('Runner 타깃 없음')
deployment = runner.build_configurations.first.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] ||
             project.build_configurations.first.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] || '13.0'
spm = runner.package_product_dependencies.find { |d| d.product_name == 'FlutterGeneratedPluginSwiftPackage' }
podfile = File.join(ios_dir, 'Podfile')
abort('SPM 패키지도 Podfile 도 없다. `flutter build ios --config-only --no-codesign` 를 먼저 실행한다.') unless spm || File.exist?(podfile)

# 1. RunnerUITests.m (patrol 문서의 내용 그대로)
src_dir = File.join(ios_dir, NAME)
FileUtils.mkdir_p(src_dir)
File.write(File.join(src_dir, "#{NAME}.m"), <<~OBJC)
  @import XCTest;
  @import patrol;
  @import ObjectiveC.runtime;

  #if !defined(PATROL_INTEGRATION_TEST_IOS_RUNNER)
  #import "PatrolIntegrationTestIosRunner.h"
  #endif

  PATROL_INTEGRATION_TEST_IOS_RUNNER(#{NAME})
OBJC

# 2. 타깃 생성 + Runner 의존성
target = project.new_target(:ui_test_bundle, NAME, :ios, deployment, nil, :objc)
target.add_dependency(runner)
# new_target이 SDK 버전이 박힌 경로로 Foundation.framework를 넣는다. 필요 없으니 지운다.
target.frameworks_build_phase.files.dup.each do |bf|
  ref = bf.file_ref
  bf.remove_from_project
  ref&.remove_from_project
end
fw_group = project.main_group.children.find { |g| g.display_name == 'Frameworks' && g.is_a?(Xcodeproj::Project::Object::PBXGroup) }
fw_group&.recursive_children&.select { |g| g.is_a?(Xcodeproj::Project::Object::PBXGroup) && g.children.empty? }&.each(&:remove_from_project)
fw_group.remove_from_project if fw_group && fw_group.children.empty?
group = project.main_group.new_group(NAME, NAME)
target.add_file_references([group.new_reference("#{NAME}.m")])

# 3. 빌드 구성: Runner와 같은 이름/같은 xcconfig(Flutter/Debug.xcconfig 등)를 쓴다.
#    new_target은 Debug/Release만 만들므로 Profile 등 나머지를 채운다.
runner.build_configurations.each do |rc|
  cfg = target.build_configurations.find { |c| c.name == rc.name } ||
        target.add_build_configuration(rc.name, rc.name =~ /debug/i ? :debug : :release)
  cfg.base_configuration_reference = rc.base_configuration_reference
  s = cfg.build_settings
  s['PRODUCT_BUNDLE_IDENTIFIER'] = "#{bundle_id}.#{NAME}"
  s['PRODUCT_NAME'] = '$(TARGET_NAME)'
  s['TEST_TARGET_NAME'] = 'Runner'
  s['IPHONEOS_DEPLOYMENT_TARGET'] = deployment
  s['GENERATE_INFOPLIST_FILE'] = 'YES'
  s['ENABLE_USER_SCRIPT_SANDBOXING'] = 'NO'
  s['CLANG_ENABLE_MODULES'] = 'YES'
  s['CODE_SIGN_STYLE'] = 'Automatic'
  s['TARGETED_DEVICE_FAMILY'] = '1,2'
end

# 4. Build Phases: xcode_backend build -> Sources -> Frameworks -> Resources -> xcode_backend embed_and_thin
build = target.new_shell_script_build_phase('xcode_backend build')
build.shell_script = "/bin/sh \"$FLUTTER_ROOT/packages/flutter_tools/bin/xcode_backend.sh\" build\n"
build.always_out_of_date = '1'
target.build_phases.delete(build)
target.build_phases.unshift(build)
embed = target.new_shell_script_build_phase('xcode_backend embed_and_thin')
embed.shell_script = "/bin/sh \"$FLUTTER_ROOT/packages/flutter_tools/bin/xcode_backend.sh\" embed_and_thin\n"
embed.input_paths = ['${TARGET_BUILD_DIR}/${INFOPLIST_PATH}']
embed.always_out_of_date = '1'

# 5. 플러그인 연결: SPM이면 FlutterGeneratedPluginSwiftPackage, CocoaPods면 Podfile (둘 다 있으면 둘 다)
if spm
  dep = project.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
  dep.product_name = 'FlutterGeneratedPluginSwiftPackage'
  target.package_product_dependencies << dep
  bf = project.new(Xcodeproj::Project::Object::PBXBuildFile)
  bf.product_ref = dep
  target.frameworks_build_phase.files << bf
  puts 'SPM: FlutterGeneratedPluginSwiftPackage 를 RunnerUITests 에 연결했다.'
end
if File.exist?(podfile)
  text = File.read(podfile)
  unless text.include?("target '#{NAME}'")
    # target 'Runner' do 바로 다음 줄에 중첩 타깃을 넣는다.
    text.sub!(/^([ \t]*)target 'Runner' do[ \t]*\n/) { "#{$&}#{$1}  target '#{NAME}' do\n#{$1}    inherit! :complete\n#{$1}  end\n" } or
      abort("Podfile 에서 target 'Runner' do 를 찾지 못했다. 수동으로 추가한다.")
    File.write(podfile, text)
  end
  puts "CocoaPods: Podfile 에 #{NAME} 를 추가했다. 이어서 `cd ios && pod install` 을 실행한다."
end

project.save

# 6. 스킴: Runner 스킴의 Test에 RunnerUITests 추가, 모든 테스트의 병렬 실행 끔(병렬이면 Patrol이 깨진다)
scheme_path = File.join(project_path, 'xcshareddata', 'xcschemes', 'Runner.xcscheme')
if File.exist?(scheme_path)
  scheme = Xcodeproj::XCScheme.new(scheme_path)
  scheme.test_action.add_testable(Xcodeproj::XCScheme::TestAction::TestableReference.new(target))
  scheme.test_action.testables.each { |t| t.xml_element.attributes['parallelizable'] = 'NO' }
  scheme.save!
else
  warn "경고: #{scheme_path} 없음. flavor 스킴이면 각 스킴의 Test에 #{NAME}를 추가하고 병렬 실행을 끈다."
end

puts "완료: #{NAME} (bundle id #{bundle_id}.#{NAME}, iOS #{deployment})"
