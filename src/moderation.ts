import { Alert, Platform } from 'react-native';

// Report or hide someone else's comment or photo (App Store rule for content people post).
export function moderate(name: string, onReport: () => Promise<boolean>, onHide: () => void) {
  const report = async () => {
    const ok = await onReport();
    if (Platform.OS !== 'web') Alert.alert(ok ? 'Reported' : "Couldn't send the report", ok ? 'The leaders will look at it.' : 'Try again in a moment.');
  };
  if (Platform.OS === 'web') { if (window.confirm('Report this to the leaders?')) report(); return; }
  Alert.alert(name, undefined, [
    { text: 'Report to the leaders', onPress: report },
    { text: `Hide everything from ${name}`, style: 'destructive', onPress: onHide },
    { text: 'Cancel', style: 'cancel' },
  ]);
}
