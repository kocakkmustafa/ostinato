# frozen_string_literal: true

# Writes a throwaway Xcode project that holds only the UI test of tapper.swift,
# so the app's own project stays untouched.
# Usage: ruby make_tapper.rb OUTPUT_DIR tapper.swift
require 'fileutils'
require 'xcodeproj'

out, source = ARGV
FileUtils.rm_rf(out)
FileUtils.mkdir_p(out)
File.write(File.join(out, 'Host.swift'), <<~SWIFT)
  import SwiftUI
  @main struct TapperHostApp: App {
    var body: some Scene { WindowGroup { Text("tapper") } }
  }
SWIFT
FileUtils.cp(source, File.join(out, 'Tapper.swift'))

project = Xcodeproj::Project.new(File.join(out, 'Tapper.xcodeproj'))
host = project.new_target(:application, 'TapperHost', :ios, '16.0')
tests = project.new_target(:ui_test_bundle, 'TapperUITests', :ios, '16.0')
host.add_file_references([project.new_file('Host.swift')])
tests.add_file_references([project.new_file('Tapper.swift')])
tests.add_dependency(host)
{ host => 'com.yulalab.tapper', tests => 'com.yulalab.tapper.uitests' }.each do |target, id|
  target.build_configurations.each do |config|
    config.build_settings.merge!(
      'PRODUCT_BUNDLE_IDENTIFIER' => id,
      'PRODUCT_NAME' => '$(TARGET_NAME)',
      'GENERATE_INFOPLIST_FILE' => 'YES',
      'INFOPLIST_KEY_UILaunchScreen_Generation' => 'YES',
      'SWIFT_VERSION' => '5.0',
      'CODE_SIGNING_ALLOWED' => 'NO'
    )
    config.build_settings['TEST_TARGET_NAME'] = 'TapperHost' if target == tests
  end
end
project.save
scheme = Xcodeproj::XCScheme.new
scheme.add_build_target(host)
scheme.add_test_target(tests)
scheme.save_as(project.path, 'Tapper', true)
