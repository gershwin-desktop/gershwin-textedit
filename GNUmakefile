include $(GNUSTEP_MAKEFILES)/common.make

GNUSTEP_INSTALLATION_DOMAIN =	SYSTEM

APP_NAME=			TextEdit
PACKAGE_NAME=			TextEdit
TextEdit_PRINCIPAL_CLASS=	NSApplication
TextEdit_APPLICATION_ICON=	TextEdit.png

#
# Resource files
#
TextEdit_MAIN_MODEL_FILE=	Edit.gorm
TextEdit_RESOURCE_FILES= \
	TextEdit.png \
	Encodings.txt \
	ScriptingInfo.plist \
	TextEditInfo.plist \
	ApplicationScripting.xlp \
	rtf.tiff \
	rtfd.tiff \
	text.tiff

# The interface files exist in English only and are translated as they
# load, so they are not localized resources.
TextEdit_RESOURCE_FILES += \
	Document.gorm \
	Edit.gorm \
	LinkPanel.gorm \
	StylesPanel.gorm \
	EncodingAccessory.gorm \
	Preferences.gorm

TextEdit_LOCALIZED_RESOURCE_FILES= \
	Localizable.strings

TextEdit_LANGUAGES= English German French Spanish Italian Japanese

#
# Source
#
TextEdit_HEADER_FILES= \
	Controller.h \
	Document.h \
	DocumentReadWrite.h \
	MultiplePageView.h \
	Preferences.h \
	ScalingScrollView.h \
	TextView.h \
	StylesPanel.h \
	PropertiesPanel.h \
	FileObserver.h \
	Localization.h \
	TextFormat.h

TextEdit_OBJC_FILES= \
	Controller.m \
	Document.m \
	Document+scripting.m \
	DocumentReadWrite.m \
	MultiplePageView.m \
	Preferences.m \
	ScalingScrollView.m \
	TextView.m \
	StylesPanel.m \
	PropertiesPanel.m \
	FileObserver.m \
	Localization.m \
	STScriptingSupport.m \
	TextFormat.m

TextEdit_OBJC_FILES += Edit_main.m

-include GNUmakefile.preamble

include $(GNUSTEP_MAKEFILES)/application.make

-include GNUmakefile.postamble
