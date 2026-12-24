Pod::Spec.new do |s|
  s.name             = 'manba_sdk'
  s.version          = '0.1.0'
  s.summary          = 'Install attribution for Flutter.'
  s.description      = <<-DESC
Reads the Apple Ads token, and keeps state out of backups.
                       DESC
  s.homepage         = 'https://github.com'
  s.license          = { :file => '../LICENSE' }
  s.author           = { 'Manba' => '' }
  s.source           = { :path => '.' }
  s.source_files = 'manba_sdk/Sources/manba_sdk/**/*.swift'
  s.dependency 'Flutter'
  s.weak_frameworks = 'AdServices'
  s.platform = :ios, '15.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'
  s.resource_bundles = {'manba_sdk_privacy' => ['manba_sdk/Sources/manba_sdk/PrivacyInfo.xcprivacy']}
end
