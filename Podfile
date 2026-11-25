platform :ios, '17.0'
install! 'cocoapods', :warn_for_unused_master_specs_repo => false
use_frameworks! :linkage => :static

target 'RainbowSwift' do
  pod 'TrustWalletCore', '3.1.36'

  target 'RainbowSwiftUITests' do
    inherit! :search_paths
  end

  target 'RainbowSwiftTests' do
    inherit! :search_paths
  end
end

post_install do |installer|
  installer.pods_project.targets.each do |target|
    target.build_configurations.each do |config|
      config.build_settings['IPHONEOS_DEPLOYMENT_TARGET'] = '15.0'
      config.build_settings['CODE_SIGNING_ALLOWED'] = 'NO'
    end
  end
end
