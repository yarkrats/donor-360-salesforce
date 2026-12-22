const { jestConfig } = require('@salesforce/sfdx-lwc-jest/config');

module.exports = {
    ...jestConfig,
    moduleNameMapper: {
        ...jestConfig.moduleNameMapper,
        // Platform modules that sfdx-lwc-jest has no (complete) stub for.
        '^lightning/modal$': '<rootDir>/jest-mocks/lightning/modal',
        '^lightning/navigation$': '<rootDir>/jest-mocks/lightning/navigation',
        '^lightning/platformUtilityBarApi$': '<rootDir>/jest-mocks/lightning/platformUtilityBarApi'
    },
    modulePathIgnorePatterns: ['<rootDir>/.localdevserver']
};
