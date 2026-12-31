"""Decide whether the output of acceptance-body.ps1 passes. Usage: check_acceptance.py <qm-guest-exec.json>"""
import json
import sys


def evaluate(result):
    """Return the failed checks of one acceptance result."""
    def section(name):
        return result.get(name) or {}

    checks = {
        'administrator password is accepted': section('OwnCredential').get('Success') is True,
        'wrong password is rejected with 1326': section('WrongCredential').get('Win32Error') == 1326,
        'vioscsi is running': section('VioScsi').get('State') == 'Running',
        'cloud-init state is applied and access is ready':
            section('AppliedState').get('result') == 'Applied' and section('AppliedState').get('access_ready') is True,
        'Remote Desktop is enabled': section('RDPPolicy').get('fDenyTSConnections') == 0,
        'the Remote Desktop firewall rule is enabled': section('RDPFirewall').get('Enabled') == 'True',
        'TCP 3389 is listening': bool(result.get('RDPListener')),
        'NLA is required': section('RDPCertificateBinding').get('UserAuthenticationRequired') == 1,
        'account lockout is off': result.get('LockoutThreshold') == 'Never',
        'WebView2 Runtime is installed': result.get('WebView2Installed') is True,
    }
    return [name for name, passed in checks.items() if not passed]


def main(path):
    with open(path, encoding='utf-8') as stream:
        guest = json.load(stream)
    lines = [line for line in guest.get('out-data', '').splitlines() if line.startswith('{')]
    if not lines:
        print('FAIL no acceptance result:', guest.get('err-data', '')[:500])
        return 1
    failures = evaluate(json.loads(lines[-1]))
    for message in failures:
        print('FAIL', message)
    if not failures:
        print('ACCEPTANCE_PASS')
    return 1 if failures else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1]))
